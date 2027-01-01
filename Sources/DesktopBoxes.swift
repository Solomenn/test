// 桌面盒子：在桌面上放几个磨砂玻璃盒子，把 ~/Desktop 里的文件和文件夹分到盒子里显示。
//
// 文件本身不动：盒子只是显示方式，文件一直在 ~/Desktop 里，路径不变。
// 桌面原来的图标用系统设置里的开关藏起来（系统设置 > 桌面与程序坞 > 显示项目 > 在桌面上），退出程序时恢复。
//
// 一个桌面文件进哪个盒子？按顺序看：
//   用户拖进过某个盒子 → 进那个盒子（记在 Saved.assign 里）
//   名字包含某个自建盒子的规则关键词 → 进那个盒子（例：规则写了"简历"，"简历.pdf"就进这个盒子）
//   都不是 → 按类型进：文件夹、文档、图片、其他
// 另外两种盒子不看桌面：
//   "最近使用"：显示整个用户文件夹里 7 天内打开过的文件（向 Spotlight 查询）
//   文件夹盒子：显示用户选的某个文件夹（例如"下载"）里的东西
import AppKit
import Carbon
import Quartz
import QuickLookThumbnailing
import ServiceManagement
import UniformTypeIdentifiers

let titleHeight: CGFloat = 32
// 动画时长（秒）：盒子伸缩、淡入淡出
//   测试用：设置里有 slowAnimations（例如 8）时，所有动画都放慢这么多倍，方便一帧一帧截图；平时没有这项设置，按原速
func animTime(_ t: Double) -> Double {
    let slow = UserDefaults.standard.double(forKey: "slowAnimations")
    return t * (slow > 0 ? slow : 1)
}
// 淡入：先变透明，再在 0.18 秒里变回不透明
@MainActor func fadeIn(_ panels: [NSPanel]) {
    panels.forEach { $0.alphaValue = 0 }
    NSAnimationContext.runAnimationGroup { c in
        c.duration = animTime(0.18)
        panels.forEach { $0.animator().alphaValue = 1 }
    }
}
// 圆角：展开时 18 点；收起时只剩 32 点高的标题，圆角取一半（16 点），两头是半圆，像一颗胶囊
let cornerRadius: CGFloat = 18
// 盒子平时所在的层：桌面图标那一层 + 3，在桌面图标上面、普通窗口下面
let deskLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 3)

// MARK: - 保存的数据

// portal：文件夹盒子，显示 BoxInfo.path 这个文件夹
enum Kind: String, Codable { case recent, folder, document, image, other, custom, portal }
enum ViewMode: String, Codable { case list, icon }
enum SortKey: String, Codable { case name, date, size, kind }

// 一个盒子。x、y、w、h 是展开时的位置和大小（屏幕坐标，y 从屏幕底边往上算）
// 后面几项是右键菜单里的设置，没设过时是 nil，按"默认"那一栏算：
//   collapsed     收起（双击标题，或"点击标题展开"时单击标题切换）  默认 false
//   view          显示方式                默认 列表
//   sort          排序                    默认 名称（"最近使用"永远按打开时间）
//   autoCollapse  展开方式是"鼠标移上去时展开"  默认 false
//   clickFold     展开方式是"点击标题展开"      默认 false
//     两个都是 false → 展开方式是"一直展开"
//   locked        锁定位置和大小          默认 false
//   color         底色                    默认 无
//   rules         自动放入规则的关键词    默认 没有；只有自建盒子用
//   path          文件夹盒子显示的文件夹  只有文件夹盒子用
struct BoxInfo: Codable {
    var id: String
    var name: String
    var kind: Kind
    var x: Double, y: Double, w: Double, h: Double
    var collapsed = false
    var view: ViewMode?
    var sort: SortKey?
    var autoCollapse: Bool?
    var clickFold: Bool?
    var locked: Bool?
    var color: String?
    var rules: [String]?
    var path: String?
}

// assign：文件名 → 盒子 id，只记用户拖过的桌面文件
// inode：文件名 → 文件编号。用户在访达里给文件改名后，编号不变，靠它认出是同一个文件，改名后还在原来的盒子
struct Saved: Codable {
    var boxes: [BoxInfo] = []
    var assign: [String: String] = [:]
    var inode: [String: UInt64] = [:]
}

// 盒子里的一项。date 只有"最近使用"用（上次打开的时间）
struct Entry: Equatable {
    var url: URL
    var name: String
    var kind: Kind
    var modified: Date
    var size: Int64 = 0
    var date: Date?
}

// 底色：菜单里的名字 → 颜色
let colors: [(String, NSColor)] = [("红", .systemRed), ("橙", .systemOrange), ("黄", .systemYellow), ("绿", .systemGreen),
                                   ("蓝", .systemBlue), ("紫", .systemPurple), ("灰", .systemGray)]

// MARK: - 桌面图标的开关

// 程序改动的两个系统设置，都在 com.apple.WindowManager 里：
//   StandardHideDesktopIcons：系统设置"在桌面上显示项目"，true = 藏起桌面图标
//   EnableStandardClickToShowDesktop：系统设置"点按墙纸以显示桌面"，没设过或 true = 始终（点一下壁纸，藏起来的桌面图标会浮出来，盖住盒子）
// 打开盒子时：图标还显示着 → 藏起来，记下 iconsHiddenByUs = true；"点按墙纸以显示桌面"是始终 → 关掉，记下 clickOffByUs = true
// 退出时：只把程序自己改过的改回去；用户自己早就改好的设置不碰
enum DesktopIcons {
    static let domain = "com.apple.WindowManager" as CFString
    static let hideKey = "StandardHideDesktopIcons" as CFString
    static let clickKey = "EnableStandardClickToShowDesktop" as CFString
    static func read(_ key: CFString, default d: Bool) -> Bool {
        CFPreferencesAppSynchronize(domain)
        var ok: DarwinBoolean = false
        let v = CFPreferencesGetAppBooleanValue(key, domain, &ok)
        return ok.boolValue ? v : d
    }
    static func set(_ key: CFString, _ v: Bool) {
        CFPreferencesSetAppValue(key, v as CFBoolean, domain)
        CFPreferencesAppSynchronize(domain)
    }
    static var hidden: Bool { read(hideKey, default: false) }
    static func hide() {
        let d = UserDefaults.standard
        if !hidden { d.set(true, forKey: "iconsHiddenByUs"); set(hideKey, true) }
        if read(clickKey, default: true) { d.set(true, forKey: "clickOffByUs"); set(clickKey, false) }
    }
    static func restore() {
        let d = UserDefaults.standard
        if d.bool(forKey: "iconsHiddenByUs") { set(hideKey, false); d.set(false, forKey: "iconsHiddenByUs") }
        if d.bool(forKey: "clickOffByUs") { set(clickKey, true); d.set(false, forKey: "clickOffByUs") }
        d.synchronize()
    }
}

// 守着主程序的小进程：主程序意外退出（崩溃、被强制结束）时，由它把桌面图标恢复，免得桌面空着
//   主程序启动时用 --guard 主程序进程号 再运行一份自己；这一份平时睡着，不占 CPU
//   主程序结束 3 秒后：主程序又打开了（例如正在更新）→ 什么也不做；没有 → 恢复桌面图标
enum Guard {
    static func start() {
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
        let args = [Bundle.main.executablePath!, "--guard", "\(getpid())"]
        var argv: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) }
        argv.append(nil)
        var pid: pid_t = 0
        posix_spawn(&pid, args[0], nil, &attr, argv, environ)
        argv.forEach { free($0) }
        posix_spawnattr_destroy(&attr)
    }
    static func run(_ pid: pid_t) {
        let q = kqueue()
        var ev = kevent(ident: UInt(pid), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD), fflags: NOTE_EXIT, data: 0, udata: nil)
        var out = ev
        // 登记失败（主程序已经结束了）→ 直接往下走
        if kevent(q, &ev, 1, nil, 0, nil) == 0 { while kevent(q, nil, 0, &out, 1, nil) < 0 && errno == EINTR {} }
        sleep(3)
        if NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").isEmpty { DesktopIcons.restore() }
    }
}

// MARK: - 图标和缩略图

@MainActor
enum Thumbs {
    static let cache = NSCache<NSString, NSImage>()
    static func key(_ e: Entry) -> String { "\(e.url.path)|\(e.modified.timeIntervalSince1970)" }
    // 先给系统图标；图标模式下，图片和 PDF 再在后台生成缩略图，好了以后调用 done
    //   列表模式图标只有 16 点，看不出缩略图的内容，所以 thumb = false，只用系统图标
    static func load(_ e: Entry, thumb: Bool, done: @escaping (NSImage) -> Void) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: e.url.path)
        guard thumb, e.kind == .image || e.url.pathExtension.lowercased() == "pdf" else { return icon }
        if let img = cache.object(forKey: key(e) as NSString) { return img }
        let k = key(e)
        let r = QLThumbnailGenerator.Request(fileAt: e.url, size: CGSize(width: 32, height: 32), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { rep, _ in
            guard let img = rep?.nsImage else { return }
            DispatchQueue.main.async { cache.setObject(img, forKey: k as NSString); done(img) }
        }
        return icon
    }
}

// MARK: - 盒子里的一格

// 鼠标点在图标或名字上时，都交给这一格处理；正在改名时才交给名字输入框
final class CellView: NSView {
    weak var editing: NSView?
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let v = super.hitTest(point) else { return nil }
        if let e = editing, v == e || v.isDescendant(of: e) { return v }
        return self
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// 两种显示方式共用的部分：选中时的浅色底、图标、名字
class FileCell: NSCollectionViewItem {
    let icon = NSImageView()
    let label = NSTextField(labelWithString: "")
    let back = NSView()
    var entry: Entry?
    var thumb: Bool { false }
    override func loadView() {
        let v = CellView()
        back.wantsLayer = true
        back.layer?.cornerRadius = 6
        icon.imageScaling = .scaleProportionallyUpOrDown
        label.textColor = .white
        [back, icon, label].forEach { v.addSubview($0) }
        view = v
        setUp()
    }
    func setUp() {}
    func show(_ e: Entry) {
        entry = e
        label.stringValue = e.name
        view.toolTip = e.name
        view.needsLayout = true
        icon.image = Thumbs.load(e, thumb: thumb) { [weak self] img in if self?.entry == e { self?.icon.image = img } }
    }
    override var isSelected: Bool {
        didSet { back.layer?.backgroundColor = isSelected ? NSColor.white.withAlphaComponent(0.2).cgColor : nil }
    }
    override func prepareForReuse() { super.prepareForReuse(); isSelected = false }
}

// 列表模式的一行：16 点小图标、名字、右边的日期
//   日期：桌面盒子和文件夹盒子写修改时间，"最近使用"写上次打开的时间
//   今天的写几点几分，昨天的写"昨天"，更早的写几月几日
final class ListCell: FileCell {
    let time = NSTextField(labelWithString: "")
    override func setUp() {
        label.font = .systemFont(ofSize: 12.5)
        label.lineBreakMode = .byTruncatingMiddle
        time.font = .systemFont(ofSize: 11)
        time.textColor = NSColor.white.withAlphaComponent(0.55)
        time.alignment = .right
        view.addSubview(time)
    }
    override func show(_ e: Entry) {
        super.show(e)
        let d = e.date ?? e.modified
        let f = DateFormatter()
        f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "M月d日"
        time.stringValue = d == .distantPast ? "" : Calendar.current.isDateInYesterday(d) ? "昨天" : f.string(from: d)
        if e.date != nil { view.toolTip = (e.url.path as NSString).abbreviatingWithTildeInPath }
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        let b = view.bounds
        back.frame = b.insetBy(dx: 2, dy: 1)
        icon.frame = NSRect(x: 8, y: (b.height - 16) / 2, width: 16, height: 16)
        time.frame = NSRect(x: b.width - 62, y: (b.height - 15) / 2, width: 54, height: 15)
        label.frame = NSRect(x: 30, y: (b.height - 17) / 2, width: b.width - 30 - 66, height: 17)
    }
}

// 图标模式的一格：32 点图标，下面最多两行名字
final class IconCell: FileCell {
    override var thumb: Bool { true }
    override func setUp() {
        label.font = .systemFont(ofSize: 11)
        label.alignment = .center
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byWordWrapping
    }
    // 名字两行放不下时，省略中间、留住开头和结尾，不然"xxx (1)"和"xxx (2)"看起来一样
    //   例：neelnanda-thoughtmemo (2) → neelnanda-…tmemo (2)
    func fit(_ name: String, width: CGFloat) -> String {
        let ok = { (t: String) -> Bool in
            let r = (t as NSString).boundingRect(with: NSSize(width: width - 5, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: self.label.font!])
            return r.height <= 29
        }
        if ok(name) { return name }
        let c = Array(name)
        var keep = c.count - 1
        while keep > 4 {
            let t = String(c.prefix(keep - keep / 2)) + "…" + String(c.suffix(keep / 2))
            if ok(t) { return t }
            keep -= 1
        }
        return name
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        let b = view.bounds
        back.frame = b.insetBy(dx: 2, dy: 2)
        icon.frame = NSRect(x: (b.width - 32) / 2, y: b.height - 40, width: 32, height: 32)
        label.frame = NSRect(x: 3, y: 3, width: b.width - 6, height: 29)
        if let e = entry, !label.isEditable { label.stringValue = fit(e.name, width: b.width - 6) }
    }
}

// MARK: - 盒子里的列表

final class FileList: NSCollectionView, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    weak var box: Box!
    var picked: [URL] { selectionIndexPaths.sorted().compactMap { $0.item < box.entries.count ? box.entries[$0.item].url : nil } }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        super.mouseDown(with: event)
        if event.clickCount == 2, indexPathForItem(at: convert(event.locationInWindow, from: nil)) != nil { box.open() }
    }
    // 右键点在没选中的文件上 → 先改成只选中它；点在空白处 → 弹出盒子自己的菜单
    override func menu(for event: NSEvent) -> NSMenu? {
        window?.makeKey()
        guard let p = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else { return box.boxMenu() }
        if !selectionIndexPaths.contains(p) { selectionIndexPaths = [p] }
        return box.fileMenu()
    }
    override func keyDown(with event: NSEvent) {
        let cmd = event.modifierFlags.contains(.command)
        switch event.keyCode {
        case 49 where !picked.isEmpty: box.preview()                 // 空格：快速查看
        case 36 where picked.count == 1: box.renameFile()            // 回车：改名
        case 125 where cmd: box.open()                               // ⌘↓：打开
        case 51 where cmd: box.trash()                               // ⌘⌫：移到废纸篓
        default: super.keyDown(with: event)
        }
    }
    // ⌘C 由"编辑"菜单发过来
    @objc func copy(_ sender: Any?) { box.copyFiles() }
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = self; panel.delegate = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil; panel.delegate = nil }
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { picked.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { picked[index] as NSURL }
}

// MARK: - 盒子的标题

// 拖标题移动盒子；右键弹出盒子的菜单；右边的按钮切换列表和图标
// 收起和展开：
//   展开方式是"点击标题展开" → 单击标题切换（按下到松开之间挪动超过 8 点算拖动，不切换；双击的第二下不算）
//   其他展开方式 → 双击标题切换
// 拖着文件经过标题时，收起的盒子会展开，好把文件放进去
final class TitleBar: NSView {
    weak var box: Box!
    let label = NSTextField(labelWithString: "")
    let viewButton = NSButton()
    var grab: (mouse: NSPoint, origin: NSPoint)?
    var moved = false            // 这次按下以后，鼠标挪动有没有超过 8 点（超过就是在拖动盒子）
    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.72)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        viewButton.isBordered = false
        viewButton.imagePosition = .imageOnly
        viewButton.contentTintColor = NSColor.white.withAlphaComponent(0.7)
        viewButton.alphaValue = 0
        addSubview(label)
        addSubview(viewButton)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        viewButton.frame = NSRect(x: bounds.width - 32, y: (bounds.height - 20) / 2, width: 20, height: 20)
        label.frame = NSRect(x: 36, y: (bounds.height - 17) / 2, width: max(0, bounds.width - 72), height: 17)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let v = super.hitTest(point) else { return nil }
        if v == viewButton { return v }
        return label.isEditable ? v : self
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(box.list)
        moved = false
        if event.clickCount == 2 {
            if box.info.clickFold != true { box.toggleCollapsed() }
            grab = nil
        } else {
            grab = (NSEvent.mouseLocation, window!.frame.origin)
        }
    }
    // 鼠标挪动不到 8 点 → 还算点击，盒子不动（用触控板点的时候，手指常会带着鼠标滑几点）
    // 超过 8 点 → 跟着鼠标挪盒子；锁定了就不动。挪的时候靠近别的盒子或屏幕的边、中线，或者和别的盒子间距相等 → 吸过去并画黄色辅助线（见 App.snapMove）
    override func mouseDragged(with event: NSEvent) {
        guard let g = grab, let w = window else { return }
        let m = NSEvent.mouseLocation
        if !moved, hypot(m.x - g.mouse.x, m.y - g.mouse.y) > 8 {
            moved = true
            // 伸缩动画还没放完就开始拖 → 先把动画直接放到最后，从盒子最后的位置开始拖，免得动画和鼠标抢着挪盒子
            if box.info.locked != true { box.finishAnimation(); grab?.origin = w.frame.origin }
        }
        guard box.info.locked != true, moved, let g = grab else { return }
        let raw = NSRect(origin: NSPoint(x: g.origin.x + m.x - g.mouse.x, y: g.origin.y + m.y - g.mouse.y), size: w.frame.size)
        let (f, lines) = box.app.snapMove(box, raw)
        w.setFrameOrigin(f.origin)
        box.app.guides.show(lines)
    }
    override func mouseUp(with event: NSEvent) {
        guard grab != nil else { return }
        grab = nil
        box.app.guides.hide()
        if moved { if box.info.locked != true { box.saveFrame() } } else if box.info.clickFold == true && event.clickCount < 2 { box.toggleCollapsed() }
    }
    override func menu(for event: NSEvent) -> NSMenu? { window?.makeKey(); return box.boxMenu() }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { box.dragOver(); return [] }
}

// 盖在盒子最上面的一层，做三件事：
//   没有液态玻璃（macOS 26 以前）时画一圈细边框；液态玻璃自己有亮边，不画
//   鼠标在盒子上、盒子展开、没锁定时，在右下角画两道斜线，提示这里可以拖
//   边缘 6 点宽的一圈（右下角放宽到 20 点）：拖它改大小，中间的点击都让给下面的内容。
//     盒子朝上展开时，标题在最下面，这个放宽的角和斜线换到右上角
//     右下角要放宽：盒子是圆角，最角落是透明的，点击会穿过去，所以要能在圆角里面一点的地方拖
//   鼠标进出盒子时告诉盒子（自动收起要用）
final class EdgeView: NSView {
    weak var box: Box!
    var grab: (mouse: NSPoint, frame: NSRect, left: Bool, right: Bool, top: Bool, bottom: Bool)?
    func edges(_ p: NSPoint) -> (Bool, Bool, Bool, Bool) {
        let b = bounds, up = box.up
        let corner = p.x > b.width - 20 && (up ? p.y > b.height - 20 : p.y < 20)
        return (p.x < 6, p.x > b.width - 6 || corner, p.y > b.height - 6 || (corner && up), p.y < 6 || (corner && !up))
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        guard !box.folded, box.info.locked != true, bounds.contains(p) else { return nil }
        let e = edges(p)
        return e.0 || e.1 || e.2 || e.3 ? self : nil
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { box.setHot(true); box.hover(true) }
    override func mouseExited(with event: NSEvent) { box.setHot(false); box.hover(false) }
    override func mouseDown(with event: NSEvent) {
        let e = edges(convert(event.locationInWindow, from: nil))
        grab = (NSEvent.mouseLocation, window!.frame, e.0, e.1, e.2, e.3)
    }
    // 拖哪条边就动哪条边，对边不动；最小 180 × 110
    //   动的那条边靠近别的盒子或屏幕的边，或者宽、高接近别的盒子 → 吸过去，对齐的边画黄色辅助线（见 App.snapResize）
    override func mouseDragged(with event: NSEvent) {
        guard let g = grab else { return }
        let m = NSEvent.mouseLocation, dx = m.x - g.mouse.x, dy = m.y - g.mouse.y
        var (x0, x1, y0, y1) = (g.frame.minX, g.frame.maxX, g.frame.minY, g.frame.maxY)
        if g.left { x0 += dx }
        if g.right { x1 += dx }
        if g.bottom { y0 += dy }
        if g.top { y1 += dy }
        let (f, lines) = box.app.snapResize(box, NSRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), left: g.left, right: g.right, bottom: g.bottom, top: g.top)
        var (a0, a1, b0, b1) = (f.minX, f.maxX, f.minY, f.maxY)
        if g.left { a0 = min(a0, a1 - 180) }
        if g.right { a1 = max(a1, a0 + 180) }
        if g.bottom { b0 = min(b0, b1 - 110) }
        if g.top { b1 = max(b1, b0 + 110) }
        window?.setFrame(NSRect(x: a0, y: b0, width: a1 - a0, height: b1 - b0), display: true)
        box.app.guides.show(lines)
    }
    override func mouseUp(with event: NSEvent) {
        if grab != nil { box.saveFrame(resized: true) }
        grab = nil
        box.app.guides.hide()
    }
    override func draw(_ dirtyRect: NSRect) {
        if !box.liquid {
            NSColor.white.withAlphaComponent(0.16).setStroke()
            let r = box.folded ? titleHeight / 2 : cornerRadius
            let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: r, yRadius: r)
            border.lineWidth = 1
            border.stroke()
        }
        guard box.hot, !box.folded, box.info.locked != true else { return }
        NSColor.white.withAlphaComponent(0.3).setStroke()
        for d in [5.0, 9.0] {
            let p = NSBezierPath()
            p.move(to: NSPoint(x: bounds.width - 5 - d, y: box.up ? bounds.height - 5 : 5))
            p.line(to: NSPoint(x: bounds.width - 5, y: box.up ? bounds.height - 5 - d : 5 + d))
            p.stroke()
        }
    }
}

// 滚动条一直用细的、浮在内容上面的那种，不占宽度；接着鼠标时系统默认会换成粗的
// MARK: - 辅助线

// 一条辅助线：从 a 到 b（屏幕坐标，左下角为原点）
typealias Line = (a: CGPoint, b: CGPoint)

// 每块屏幕一个透明窗口，鼠标点得穿，放在盒子上面，用来画黄色辅助线
final class GuideView: NSView {
    var lines: [Line] = []
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemYellow.setStroke()
        for l in lines {
            let p = NSBezierPath()
            p.lineWidth = 1
            p.move(to: l.a)
            p.line(to: l.b)
            p.stroke()
        }
    }
}
@MainActor
final class Guides {
    var windows: [NSPanel] = []
    // 画这些线；level 是辅助线窗口的层，比盒子高一层
    func show(_ lines: [Line]) {
        let screens = NSScreen.screens
        if windows.count != screens.count {
            windows.forEach { $0.orderOut(nil) }
            windows = screens.map { _ in
                let w = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                w.isOpaque = false
                w.backgroundColor = .clear
                w.hasShadow = false
                w.ignoresMouseEvents = true
                w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
                w.contentView = GuideView()
                return w
            }
        }
        let level = NSWindow.Level(rawValue: ((NSApp.delegate as? App)?.peeking == true ? NSWindow.Level.floating : deskLevel).rawValue + 1)
        for (w, s) in zip(windows, screens) {
            w.setFrame(s.frame, display: false)
            w.level = level
            let v = w.contentView as! GuideView
            // 屏幕坐标 → 这块屏幕上窗口里的坐标
            v.lines = lines.map { (CGPoint(x: $0.a.x - s.frame.minX, y: $0.a.y - s.frame.minY), CGPoint(x: $0.b.x - s.frame.minX, y: $0.b.y - s.frame.minY)) }
            v.needsDisplay = true
            if lines.isEmpty { w.orderOut(nil) } else { w.orderFrontRegardless() }
        }
    }
    func hide() { windows.forEach { $0.orderOut(nil) } }
}

final class ThinScroll: NSScrollView {
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }
}

final class BoxPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    // 不让系统自动把盒子推到菜单栏下面或别的位置，盒子放哪儿由用户定
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
}

// 磨砂玻璃的圆角形状：一张可以拉伸的圆角矩形图，四个角按 cornerRadius 保持不变
func roundedMask() -> NSImage {
    let r = cornerRadius, s = r * 2 + 1
    let img = NSImage(size: NSSize(width: s, height: s), flipped: false) { rect in
        NSColor.black.setFill()
        NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
        return true
    }
    img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
    img.resizingMode = .stretch
    return img
}

// MARK: - 一个盒子

@MainActor
final class Box: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout, NSWindowDelegate, NSTextFieldDelegate {
    var info: BoxInfo
    unowned let app: App
    let panel: BoxPanel
    let glass: NSView            // 盒子的底：macOS 26 起是液态玻璃（和程序坞一样），之前是磨砂玻璃
    let content: NSView          // 盒子里的东西都放在这里面，铺满整个盒子
    let tint = NSView()          // 磨砂玻璃上的底色（液态玻璃用它自己的 tintColor，不用这个）
    var liquid: Bool { if #available(macOS 26.0, *) { return true } else { return false } }
    // hot：鼠标是不是在盒子上；默认 false。在上面时，切换按钮和右下角的斜线淡入
    var hot = false
    let title = TitleBar()
    let list = FileList()
    let scroll = ThinScroll()
    let edge = EdgeView()
    var entries: [Entry] = []
    var renaming: FileCell?      // 正在改名的那一格；默认 nil
    var cancelled = false        // 改名时按了 Esc → true，这次改名不算
    // 自动收起用的两个状态，默认都是 false：
    //   hovering：鼠标进了盒子 → true；之后每 0.3 秒看一次鼠标，连着两次（约 0.6 秒）不在盒子上 → false
    //   dragging：拖着文件经过标题 → true，拖到盒子外面 → false
    var hovering = false
    var dragging = false
    // up：这次是不是朝上展开（标题在盒子最下面）；默认 false，每次展开时在 applyFrame 里重新定，收起时不变
    var up = false
    // goal：伸缩动画放完以后盒子的位置和大小；没有动画在放时是 nil
    var goal: NSRect?
    var hoverTimer: Timer?
    var dragTimer: Timer?
    var mode: ViewMode { info.view ?? .list }
    // 现在是不是只剩标题：
    //   在拖着文件经过 → 不是（临时展开，好放文件）
    //   收起了（双击标题，或者"点击标题展开"时单击标题）→ 是
    //   展开方式是"鼠标移上去时展开"，鼠标不在上面，也没在改名 → 是
    //   其他 → 不是
    var folded: Bool {
        if dragging { return false }
        return info.collapsed || (info.autoCollapse == true && !hovering && renaming == nil)
    }

    init(_ info: BoxInfo, app: App) {
        self.info = info
        self.app = app
        panel = BoxPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let c = NSView()
        content = c
        if #available(macOS 26.0, *) {
            let g = NSGlassEffectView()
            g.cornerRadius = cornerRadius
            g.contentView = c
            glass = g
        } else {
            let v = NSVisualEffectView()
            v.material = .hudWindow
            v.blendingMode = .behindWindow
            v.state = .active
            v.maskImage = roundedMask()
            v.addSubview(c)
            glass = v
        }
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.level = app.peeking ? .floating : deskLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.delegate = self

        panel.contentView = glass
        tint.wantsLayer = true
        tint.layer?.cornerRadius = cornerRadius
        tint.layer?.masksToBounds = true

        title.box = self
        title.label.stringValue = info.name
        title.label.delegate = self
        title.viewButton.target = self
        title.viewButton.action = #selector(toggleView)
        list.box = self
        let layout = NSCollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        list.collectionViewLayout = layout
        list.register(ListCell.self, forItemWithIdentifier: .init("list"))
        list.register(IconCell.self, forItemWithIdentifier: .init("icon"))
        list.isSelectable = true
        list.allowsMultipleSelection = true
        list.allowsEmptySelection = true
        list.backgroundColors = [.clear]
        list.dataSource = self
        list.delegate = self
        list.registerForDraggedTypes([.fileURL])
        list.setDraggingSourceOperationMask(.every, forLocal: false)
        list.setDraggingSourceOperationMask(.every, forLocal: true)
        scroll.documentView = list
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        edge.box = self
        [tint, scroll, title, edge].forEach { content.addSubview($0) }
        applyLook()
        applyFrame()
    }

    // MARK: 外观、位置和大小

    // 底色和切换按钮的图标跟着设置走
    func applyLook() {
        let c = colors.first { $0.0 == info.color }?.1
        if #available(macOS 26.0, *), let g = glass as? NSGlassEffectView {
            g.tintColor = c?.withAlphaComponent(0.4)
        } else {
            tint.layer?.backgroundColor = c?.withAlphaComponent(0.22).cgColor
        }
        // 按钮显示"点了会变成什么"：现在是列表 → 显示格子；现在是图标 → 显示列表
        title.viewButton.image = NSImage(systemSymbolName: mode == .list ? "square.grid.2x2" : "list.bullet", accessibilityDescription: mode == .list ? "图标" : "列表")
        title.viewButton.toolTip = mode == .list ? "用图标显示" : "用列表显示"
        edge.needsDisplay = true
    }
    // 收起和展开时，标题的位置都不动：
    //   收起 → 只留标题
    //   展开 → 标题下面到屏幕可用区域底边的空间：
    //     放得下整个盒子 → 朝下展开
    //     放不下，标题上面的空间更大 → 朝上展开，标题在盒子最下面（例：标题贴着屏幕底部的盒子）
    //     放不下，标题下面的空间更大 → 还是朝下展开
    //     选好的那一边也放不下整个盒子 → 盒子只展开到屏幕可用区域的边，里面的内容可以滚动；设置里存的大小不变
    //   展开方式是"一直展开"的盒子，打开程序或换屏幕时（没有动画）→ 不朝上展开；底边超出屏幕可用区域就往上挪，刚好放得下
    // 展开时，这个盒子放到同一层的其他盒子上面，免得展开的部分被旁边的盒子盖住
    // animated = true：在 0.22 秒里平滑地伸缩（先慢、中间快、最后慢）；false：直接跳到新大小（打开程序、换屏幕时）
    func applyFrame(animated: Bool = false) {
        let th = Double(titleHeight), top = info.y + info.h
        let fold = folded
        var h = fold ? th : info.h
        var y = top - h
        if !fold {
            up = false
            // 标题所在的那块屏幕
            let bar = NSRect(x: info.x, y: top - th, width: info.w, height: th)
            let area = { (s: NSScreen) -> CGFloat in let r = s.frame.intersection(bar); return r.width * r.height }
            if let vf = NSScreen.screens.max(by: { area($0) < area($1) })?.visibleFrame, y < vf.minY {
                if !animated && info.autoCollapse != true && info.clickFold != true {
                    y = vf.minY
                } else {
                    let below = top - vf.minY, above = vf.maxY - (top - th)
                    up = above > below
                    h = min(info.h, max(up ? above : below, 110))
                    y = up ? top - th : top - h
                }
            }
        }
        let target = NSRect(x: info.x, y: y, width: info.w, height: h)
        if !fold {
            scroll.isHidden = false
            if panel.isVisible { panel.orderFrontRegardless() }
        }
        guard animated, panel.isVisible else {
            goal = nil
            panel.setFrame(target, display: true)
            scroll.isHidden = fold
            arrange()
            app.dump()
            return
        }
        goal = target
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = animTime(0.22)
            c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                // 动画中间状态又变了（例如鼠标刚移开又移回来）→ 以最后的状态为准，不在这里收
                if self.folded == fold { self.scroll.isHidden = fold }
                if self.goal == target { self.goal = nil }
                self.arrange()
                self.app.dump()
            }
        })
    }
    // 伸缩动画正在放 → 马上放到最后；没有动画 → 什么也不做
    func finishAnimation() {
        guard let g = goal else { return }
        goal = nil
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0
            panel.animator().setFrame(g, display: true)
        }
        panel.setFrame(g, display: true)
    }
    // 标题平时在盒子最上面，朝上展开时（up）在最下面；内容占剩下的地方
    func arrange() {
        guard let b = panel.contentView?.bounds else { return }
        let fold = b.height <= titleHeight + 1
        content.frame = b
        if #available(macOS 26.0, *), let g = glass as? NSGlassEffectView { g.cornerRadius = fold ? titleHeight / 2 : cornerRadius }
        tint.layer?.cornerRadius = fold ? titleHeight / 2 : cornerRadius
        tint.frame = b
        edge.frame = b
        edge.needsDisplay = true
        title.frame = NSRect(x: 0, y: up ? 0 : b.height - titleHeight, width: b.width, height: titleHeight)
        scroll.frame = NSRect(x: 6, y: up ? titleHeight : 6, width: max(0, b.width - 12), height: max(0, b.height - titleHeight - 6))
        list.collectionViewLayout?.invalidateLayout()
    }
    func windowDidResize(_ n: Notification) { arrange() }
    // 用户拖动或改大小以后，记下盒子的位置和大小。存的 y 总是按"朝下展开整个盒子"算：标题顶边 − 整个盒子的高
    //   resized = true（改了大小）→ 高度也记下；false（只是拖动）→ 高度不变，这样因为屏幕放不下而变矮的盒子，不会一直矮下去
    func saveFrame(resized: Bool = false) {
        let f = panel.frame
        let top = up && !folded ? f.minY + titleHeight : f.maxY
        info.x = f.minX
        info.w = f.width
        if resized && !folded { info.h = f.height }
        info.y = top - info.h
        app.save(info)
    }
    func toggleCollapsed() {
        info.collapsed.toggle()
        applyFrame(animated: true)
        app.save(info)
    }

    // 鼠标进出盒子：切换按钮在 0.15 秒里淡入淡出；右下角的斜线跟着出现或消失
    func setHot(_ v: Bool) {
        guard hot != v else { return }
        hot = v
        NSAnimationContext.runAnimationGroup { c in
            c.duration = animTime(0.15)
            title.viewButton.animator().alphaValue = v ? 1 : 0
        }
        edge.needsDisplay = true
    }

    // MARK: 自动收起

    // 鼠标进了盒子：展开，再每 0.3 秒看一次鼠标还在不在盒子上（盒子展开后尺寸变了，系统不一定会再告诉"鼠标离开"）
    //   已经在看了（hoverTimer 还在走）→ 不再开第二个
    func hover(_ inside: Bool) {
        guard info.autoCollapse == true, inside else { return }
        if !hovering { hovering = true; applyFrame(animated: true) }
        if hoverTimer?.isValid == true { return }
        var away = 0
        hoverTimer?.invalidate()
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self else { t.invalidate(); return }
                away = NSMouseInRect(NSEvent.mouseLocation, self.panel.frame, false) ? 0 : away + 1
                guard away >= 2 else { return }
                t.invalidate()
                self.hovering = false
                self.setHot(false)
                self.applyFrame(animated: true)
            }
        }
    }
    // 拖着文件经过标题：展开；之后每 0.3 秒看一次鼠标，拖到盒子外面就恢复原样
    func dragOver() {
        guard folded else { return }
        dragging = true
        applyFrame(animated: true)
        dragTimer?.invalidate()
        dragTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self else { t.invalidate(); return }
                if NSMouseInRect(NSEvent.mouseLocation, self.panel.frame, false) { return }
                t.invalidate()
                self.dragging = false
                self.applyFrame(animated: true)
            }
        }
    }

    // MARK: 内容

    // 内容没变就不重画；变了就重画，并且选中的文件还保持选中
    func show(_ new: [Entry]) {
        guard new != entries, renaming == nil else { return }
        let keep = Set(list.picked)
        entries = new
        list.reloadData()
        list.selectionIndexPaths = Set(new.indices.filter { keep.contains(new[$0].url) }.map { IndexPath(item: $0, section: 0) })
    }
    func collectionView(_ c: NSCollectionView, numberOfItemsInSection s: Int) -> Int { entries.count }
    func collectionView(_ c: NSCollectionView, itemForRepresentedObjectAt p: IndexPath) -> NSCollectionViewItem {
        let cell = c.makeItem(withIdentifier: .init(mode.rawValue), for: p) as! FileCell
        cell.show(entries[p.item])
        return cell
    }
    // 列表：一行占满宽度，高 24 点。图标：一行放得下几个 72 点宽的格子就放几个，再把格子放宽到正好铺满一行
    func collectionView(_ c: NSCollectionView, layout: NSCollectionViewLayout, sizeForItemAt p: IndexPath) -> NSSize {
        let w = max(72, scroll.contentSize.width)
        if mode == .list { return NSSize(width: w, height: 24) }
        return NSSize(width: (w / (w / 72).rounded(.down)).rounded(.down), height: 76)
    }

    // MARK: 拖放

    func collectionView(_ c: NSCollectionView, canDragItemsAt indexPaths: Set<IndexPath>, with event: NSEvent) -> Bool { true }
    func collectionView(_ c: NSCollectionView, pasteboardWriterForItemAt p: IndexPath) -> NSPasteboardWriting? { entries[p.item].url as NSURL }
    // 拖到程序坞的废纸篓上松手 → 移到废纸篓
    func collectionView(_ c: NSCollectionView, draggingSession s: NSDraggingSession, endedAt p: NSPoint, dragOperation op: NSDragOperation) {
        if op == .delete { trash() }
        app.refresh()
    }
    func dropped(_ d: NSDraggingInfo) -> [URL] {
        (d.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
    // 拖到这个盒子上时，松手能不能放、放了是移动还是拷贝？
    //   这个盒子是"最近使用" → 不能放
    //   从"最近使用"拖来 → 不能放，免得把别处的文件误搬走
    //   这个盒子是文件夹盒子：
    //     文件本来就在这个文件夹里 → 不能放
    //     其他 → 放进这个文件夹：和这个文件夹在同一块硬盘上 → 移动；按着 ⌥ 或在另一块硬盘上 → 拷贝（和拖进访达里的文件夹一样）
    //   这个盒子显示的是桌面：
    //     文件就在桌面上 → 只换个盒子，文件不动
    //     其他 → 放到桌面：同一块硬盘 → 移动；按着 ⌥ 或在另一块硬盘上 → 拷贝
    func plan(_ d: NSDraggingInfo) -> NSDragOperation {
        guard info.kind != .recent else { return [] }
        if let src = d.draggingSource as? FileList, src.box.info.kind == .recent { return [] }
        let urls = dropped(d)
        if urls.isEmpty { return [] }
        let dest = info.kind == .portal ? URL(fileURLWithPath: info.path ?? "") : app.desktop
        let inDest = { (u: URL) in u.deletingLastPathComponent().resolvingSymlinksInPath().path == dest.resolvingSymlinksInPath().path }
        if urls.allSatisfy(inDest) { return info.kind == .portal ? [] : .move }
        let vol = { (u: URL) in (try? u.resourceValues(forKeys: [.volumeURLKey]))?.volume?.path }
        let same = urls.allSatisfy { vol($0) == vol(dest) }
        return same && !NSEvent.modifierFlags.contains(.option) ? .move : .copy
    }
    func collectionView(_ c: NSCollectionView, validateDrop d: NSDraggingInfo, proposedIndexPath p: AutoreleasingUnsafeMutablePointer<NSIndexPath>, dropOperation o: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        o.pointee = .before
        p.pointee = NSIndexPath(forItem: entries.count, inSection: 0)
        return plan(d)
    }
    func collectionView(_ c: NSCollectionView, acceptDrop d: NSDraggingInfo, indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation) -> Bool {
        let op = plan(d)
        if op.isEmpty { return false }
        app.put(dropped(d), into: info, copy: op == .copy)
        return true
    }

    // MARK: 菜单

    func item(_ t: String, _ a: Selector, on: Bool = false, tag: String? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: a, keyEquivalent: "")
        i.target = self
        i.state = on ? .on : .off
        i.representedObject = tag
        return i
    }
    func sub(_ t: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let m = NSMenu()
        items.forEach { m.addItem($0) }
        let i = NSMenuItem(title: t, action: nil, keyEquivalent: "")
        i.submenu = m
        return i
    }
    var showsDesktop: Bool { info.kind != .recent && info.kind != .portal }
    func fileMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(item("打开", #selector(open)))
        m.addItem(item("在访达中显示", #selector(reveal)))
        m.addItem(item("快速查看", #selector(preview)))
        m.addItem(item("拷贝", #selector(copyFiles)))
        guard info.kind != .recent else { return m }
        m.addItem(.separator())
        if showsDesktop {
            let others = app.saved.boxes.filter { $0.kind != .recent && $0.kind != .portal && $0.id != info.id }
            m.addItem(sub("放进盒子", others.map { item($0.name, #selector(moveTo(_:)), tag: $0.id) }))
        }
        if list.picked.count == 1 { m.addItem(item("重新命名", #selector(renameFile))) }
        m.addItem(.separator())
        m.addItem(item("移到废纸篓", #selector(trash)))
        return m
    }
    // 右键点标题或盒子空白处弹出的菜单：先是这个盒子的设置，再是新建、改名、删除
    func boxMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(sub("显示方式", [item("列表", #selector(setView(_:)), on: mode == .list, tag: "list"),
                                 item("图标", #selector(setView(_:)), on: mode == .icon, tag: "icon")]))
        if info.kind != .recent {
            let s = info.sort ?? .name
            m.addItem(sub("排序", [("名称", SortKey.name), ("修改时间", .date), ("大小", .size), ("类型", .kind)].map {
                item($0.0, #selector(setSort(_:)), on: s == $0.1, tag: $0.1.rawValue)
            }))
        }
        m.addItem(sub("颜色", [item("无", #selector(setColor(_:)), on: info.color == nil, tag: "")] + colors.map {
            item($0.0, #selector(setColor(_:)), on: info.color == $0.0, tag: $0.0)
        }))
        let fm = foldMode
        m.addItem(sub("展开方式", [item("一直展开", #selector(setFoldMode(_:)), on: fm == "none", tag: "none"),
                                 item("鼠标移上去时展开", #selector(setFoldMode(_:)), on: fm == "hover", tag: "hover"),
                                 item("点击标题展开", #selector(setFoldMode(_:)), on: fm == "click", tag: "click")]))
        m.addItem(item("锁定位置和大小", #selector(toggleLock), on: info.locked == true))
        if info.kind == .custom { m.addItem(item("自动放入规则…", #selector(editRules))) }
        m.addItem(.separator())
        m.addItem(item("新建盒子", #selector(newBox)))
        m.addItem(item("新建文件夹盒子…", #selector(newPortal)))
        m.addItem(item("重新命名盒子", #selector(renameBox)))
        // 只有用户自己建的盒子能删；删掉盒子不删文件，里面的桌面文件回到按类型分的盒子
        if info.kind == .custom || info.kind == .portal { m.addItem(item("删除盒子（文件不动）", #selector(deleteBox))) }
        return m
    }
    @objc func toggleView() { info.view = mode == .list ? .icon : .list; viewChanged() }
    @objc func setView(_ s: NSMenuItem) { info.view = ViewMode(rawValue: s.representedObject as? String ?? "") ?? .list; viewChanged() }
    // 下一次重画列表时，新内容淡入（0.18 秒），不是一下子跳过去
    func fadeContent() {
        scroll.wantsLayer = true
        let t = CATransition()
        t.type = .fade
        t.duration = animTime(0.18)
        scroll.layer?.add(t, forKey: "fade")
    }
    func viewChanged() {
        applyLook()
        fadeContent()
        list.reloadData()
        arrange()
        app.save(info)
    }
    @objc func setSort(_ s: NSMenuItem) {
        info.sort = SortKey(rawValue: s.representedObject as? String ?? "")
        app.save(info)
        fadeContent()
        app.refresh()
    }
    @objc func setColor(_ s: NSMenuItem) {
        let c = s.representedObject as? String ?? ""
        info.color = c.isEmpty ? nil : c
        applyLook()
        app.save(info)
    }
    // 展开方式：none = 一直展开，hover = 鼠标移上去时展开，click = 点击标题展开
    var foldMode: String { info.autoCollapse == true ? "hover" : info.clickFold == true ? "click" : "none" }
    // 换展开方式：
    //   一直展开 → 盒子展开
    //   鼠标移上去时展开 → 这时鼠标通常正停在这个盒子上（刚点了它的菜单）→ 先保持展开，并开始盯着鼠标，移开约 0.6 秒后收起
    //   点击标题展开 → 盒子马上收起，之后单击标题展开、再单击收起
    @objc func setFoldMode(_ s: NSMenuItem) {
        let m = s.representedObject as? String ?? "none"
        info.autoCollapse = m == "hover" ? true : nil
        info.clickFold = m == "click" ? true : nil
        info.collapsed = m == "click"
        hoverTimer?.invalidate()
        hovering = false
        app.save(info)
        if m == "hover" && NSMouseInRect(NSEvent.mouseLocation, panel.frame, false) { hover(true) } else { applyFrame(animated: true) }
    }
    @objc func toggleLock() {
        info.locked = info.locked == true ? nil : true
        applyLook()
        app.save(info)
    }
    // 弹出一个小窗口，输入关键词，用逗号、顿号或空格分开；留空就是不用规则
    @objc func editRules() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "自动放入「\(info.name)」"
        a.informativeText = "桌面上名字包含这些词的文件，会自动放进这个盒子。用逗号或空格分开，例如：简历，QA"
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        f.stringValue = (info.rules ?? []).joined(separator: "，")
        a.accessoryView = f
        a.addButton(withTitle: "好")
        a.addButton(withTitle: "取消")
        a.window.initialFirstResponder = f
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let words = f.stringValue.components(separatedBy: CharacterSet(charactersIn: ",，、 ;；\n")).filter { !$0.isEmpty }
        info.rules = words.isEmpty ? nil : words
        app.save(info)
        app.refresh()
    }
    @objc func newBox() { app.newBox() }
    @objc func newPortal() { app.newPortal() }
    @objc func deleteBox() { app.deleteBox(info.id) }
    @objc func moveTo(_ s: NSMenuItem) {
        if let b = app.saved.boxes.first(where: { $0.id == s.representedObject as? String }) { app.put(list.picked, into: b, copy: false) }
    }
    @objc func open() {
        list.picked.forEach { NSWorkspace.shared.open($0) }
        app.restartSoon()
    }
    @objc func reveal() { NSWorkspace.shared.activateFileViewerSelecting(list.picked) }
    @objc func copyFiles() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(list.picked as [NSURL])
    }
    @objc func preview() {
        guard let q = QLPreviewPanel.shared() else { return }
        if q.isVisible { q.orderOut(nil); return }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        panel.makeFirstResponder(list)
        q.makeKeyAndOrderFront(nil)
    }
    @objc func trash() {
        guard info.kind != .recent else { return }
        NSWorkspace.shared.recycle(list.picked) { [weak self] _, _ in DispatchQueue.main.async { self?.app.refresh() } }
    }

    // MARK: 改名（文件和盒子用同一套：名字原地变成输入框，回车确定，Esc 取消）

    func edit(_ f: NSTextField, text: String, select: NSRange) {
        cancelled = false
        f.stringValue = text
        f.isEditable = true
        f.isSelectable = true
        f.drawsBackground = true
        f.backgroundColor = NSColor(white: 0.1, alpha: 1)
        // 盒子默认不抢最前面；改名要打字，先把本程序调到最前面，键盘输入才会进这个输入框，不会留在访达
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        panel.makeFirstResponder(f)
        f.currentEditor()?.selectedRange = select
    }
    // 正在改名（盒子名或文件名）时，用户点了别处（本程序不在最前面了，或者在别的程序里按下了鼠标）→ 和访达一样，当作改完，保存新名字
    func endEditing() {
        if title.label.isEditable { finish(title.label) } else if let c = renaming { finish(c.label) } else { return }
        panel.makeFirstResponder(list)
    }
    @objc func renameBox() { edit(title.label, text: info.name, select: NSRange(location: 0, length: (info.name as NSString).length)) }
    @objc func renameFile() {
        guard info.kind != .recent, let p = list.selectionIndexPaths.first, let cell = list.item(at: p) as? FileCell, let e = cell.entry else { return }
        renaming = cell
        (cell.view as? CellView)?.editing = cell.label
        cell.label.delegate = self
        let full = e.url.lastPathComponent as NSString
        // 只选中扩展名前面的部分；文件夹没有扩展名，全选
        edit(cell.label, text: full as String, select: NSRange(location: 0, length: e.kind == .folder ? full.length : (full.deletingPathExtension as NSString).length))
    }
    func control(_ c: NSControl, textView: NSTextView, doCommandBy s: Selector) -> Bool {
        if s == #selector(NSResponder.cancelOperation(_:)) { cancelled = true; panel.makeFirstResponder(list); return true }
        if s == #selector(NSResponder.insertNewline(_:)) { panel.makeFirstResponder(list); return true }
        return false
    }
    func controlTextDidEndEditing(_ n: Notification) {
        guard let f = n.object as? NSTextField else { return }
        finish(f)
    }
    // 结束改名：输入框里现在的文字就是新名字（按了 Esc → 不改），输入框变回普通的名字
    //   输入框已经不在编辑（已经结束过一次）→ 什么也不做
    func finish(_ f: NSTextField) {
        guard f.isEditable else { return }
        let text = (f.currentEditor()?.string ?? f.stringValue).trimmingCharacters(in: .whitespacesAndNewlines)
        f.isEditable = false
        f.isSelectable = false
        f.drawsBackground = false
        if f == title.label {
            if !cancelled && !text.isEmpty { info.name = text; app.save(info) }
            f.stringValue = info.name
        } else if let cell = renaming, let e = cell.entry {
            (cell.view as? CellView)?.editing = nil
            renaming = nil
            cell.show(e)
            if !cancelled { app.rename(e.url, to: text) }
        }
    }
}

// MARK: - 整个程序

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
    var saved = Saved()
    var boxes: [String: Box] = [:]
    var status: NSStatusItem!
    var watcher: DispatchSourceFileSystemObject?
    var portalWatchers: [String: DispatchSourceFileSystemObject] = [:]   // 文件夹盒子的 id → 盯着那个文件夹的监听
    var pending: DispatchWorkItem?
    let query = NSMetadataQuery()
    var recent: [Entry] = []     // 上一次查到的最近使用的文件；还没查完时是空的
    var recentWork: DispatchWorkItem?
    var hotKey: EventHotKeyRef?
    // on：现在是不是用盒子显示桌面；默认 true。菜单栏里取消勾选 → false：盒子收走，桌面图标回来
    var on = true
    var readable = true          // 能不能读桌面文件夹；用户没允许时 false，这时不藏桌面图标
    // peeking：盒子是不是放到了所有窗口前面；默认 false。按 ⌃⌥B → 切换；放到前面以后点了别的程序的窗口 → false
    var peeking = false
    // quickHidden：全部盒子是不是藏起来了；默认 false，每次打开程序都从 false 开始。双击桌面空白处 → 切换
    var quickHidden = false
    let guides = Guides()

    func applicationDidFinishLaunching(_ n: Notification) {
        if let d = UserDefaults.standard.data(forKey: "saved"), let s = try? JSONDecoder().decode(Saved.self, from: d) { saved = s }
        if saved.boxes.isEmpty { saved.boxes = defaultBoxes() }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "桌面盒子")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        Guard.start()
        makeEditMenu()
        registerHotKey()
        watchDoubleClick()
        // 在本程序自己的窗口里按下鼠标（左键或右键），点的不是某个盒子 → 那个盒子如果是"点击标题展开"并且展开着，收回去
        //   例：展开了"文档"，去点"面试"里的文件 → "文档"收回去；点"文档"自己里面的文件 → 不收
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in
            MainActor.assumeIsolated { self?.foldClickBoxes(except: e.window) }
            return e
        }
        // 测试用：设置里 logKeys = true 时，把程序收到的每个按键写进系统日志；平时没有这项设置，什么也不做
        if UserDefaults.standard.bool(forKey: "logKeys") {
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                NSLog("DesktopBoxes key: code=%d chars=%@", e.keyCode, e.characters ?? "")
                return e
            }
        }
        watch()
        startRecent()
        keepOnScreen()
        turnOn()
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.keepOnScreen() }
        }
        nc.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restartRecent() }
        }
        nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.boxes.values.forEach { $0.endEditing() }
                if self?.peeking == true { self?.setPeek(false) }
            }
        }
    }
    func applicationWillTerminate(_ n: Notification) { DesktopIcons.restore() }

    // 程序不显示菜单栏菜单，但 ⌘X ⌘C ⌘V ⌘A ⌘Z 这些快捷键要靠"编辑"菜单才起作用（改名时粘贴、全选），所以建一个不显示出来的
    func makeEditMenu() {
        let main = NSMenu(), edit = NSMenu(title: "编辑")
        let top = NSMenuItem()
        top.submenu = edit
        main.addItem(top)
        for (t, a, k) in [("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("拷贝", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(NSMenuItem(title: t, action: Selector(a), keyEquivalent: k))
        }
        NSApp.mainMenu = main
    }

    // MARK: 把盒子放到最前面（⌃⌥B）

    // 向系统登记 ⌃⌥B：在任何程序里按下，系统都会通知本程序
    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { (NSApp.delegate as? App)?.togglePeek() } }
            return OSStatus(0)
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x44_42_4F_58), id: 1)   // "DBOX"
        RegisterEventHotKey(UInt32(kVK_ANSI_B), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
    }
    @objc func togglePeek() { setPeek(!peeking) }

    // MARK: 双击桌面空白处：隐藏或显示全部盒子

    // 用户在别的程序上按下鼠标左键（本程序自己的盒子收不到这个通知）：
    //   先把正在改的名字算改完（点了别处），展开着的"点击标题展开"盒子都收回去

    //   再看是不是双击：系统标了"第二下"；或者和上一次按下相隔不超过系统设定的双击间隔、位置相差不到 5 点
    //     （有的情况下系统给的"第二下"标记会丢，所以自己也算一次）
    //   是双击、并且在桌面空白处 → 隐藏或显示全部盒子
    //   算成一次双击以后，忘掉这次按下，免得第三下又和第二下凑成一次双击
    var lastDown: (time: TimeInterval, p: NSPoint)?
    func watchDoubleClick() {
        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in
            let p = NSEvent.mouseLocation
            MainActor.assumeIsolated {
                guard let self else { return }
                self.boxes.values.forEach { $0.endEditing() }
                self.foldClickBoxes(except: nil)
                var double = e.clickCount == 2
                if let l = self.lastDown, e.timestamp - l.time <= NSEvent.doubleClickInterval, hypot(p.x - l.p.x, p.y - l.p.y) <= 5 { double = true }
                self.lastDown = double ? nil : (e.timestamp, p)
                App.debug("click count=\(e.clickCount) double=\(double) at \(p)")
                guard double, self.onEmptyDesktop(p) else { return }
                self.setQuickHidden(!self.quickHidden)
            }
        }
    }
    // 位置 p（左下角为原点）是不是桌面空白处：
    //   p 在屏幕可用区域（去掉菜单栏和程序坞以后的那块）外面 → 点的是菜单栏或程序坞 → 不是
    //   在里面 → 从最上面往下，一个一个看盖住这一点的窗口：
    //     本程序自己的盒子、完全透明的窗口 → 跳过
    //     桌面图标那一层或壁纸（层级小于 0）→ 是空白处
    //     普通程序（程序坞里有图标的，例如访达、Safari）的窗口 → 不是
    //     后台程序（没有程序坞图标的，例如程序坞本身、雪花、各种悬浮小工具）的窗口：
    //       铺满整个屏幕 → 这是看不见的透明窗口，鼠标点得穿 → 跳过
    //       没铺满 → 是它的小窗口或弹出的列表 → 不是
    //   都看完了也没碰到 → 是
    //   例：双击访达窗口里的文件 → 不是；双击桌面上没有盒子的地方 → 是；
    //       某个悬浮工具在屏幕上铺了一层透明窗口，再双击桌面没有盒子的地方 → 跳过那层，还是是
    func onEmptyDesktop(_ p: NSPoint) -> Bool {
        guard let top = NSScreen.screens.first?.frame.maxY,
              let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }), NSMouseInRect(p, screen.visibleFrame, false),
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        let q = CGPoint(x: p.x, y: top - p.y)
        for w in list {
            guard let b = w[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: b), rect.contains(q) else { continue }
            let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? 0
            if pid == getpid() || ((w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1) == 0 { continue }
            let layer = (w[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let owner = (w[kCGWindowOwnerName as String] as? String) ?? "?"
            if layer < 0 { App.debug("desktop under click: \(owner) layer \(layer)"); return true }
            let regular = NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
            let fullScreen = rect.width >= screen.frame.width - 1 && rect.height >= screen.frame.height - 40
            App.debug("window under click: \(owner) layer \(layer) regular \(regular) fullScreen \(fullScreen) \(rect)")
            if regular || !fullScreen { return false }
        }
        return true
    }
    // 展开方式是"点击标题展开"、现在展开着的盒子 → 收回去；except 是这次点到的窗口，点在哪个盒子上，那个盒子不收
    //   点的是快速查看的窗口 → 一个都不收（正在看盒子里的文件）
    func foldClickBoxes(except w: NSWindow?) {
        if w is QLPreviewPanel { return }
        for b in boxes.values where b.info.clickFold == true && !b.info.collapsed && b.panel !== w {
            b.info.collapsed = true
            b.applyFrame(animated: true)
            save(b.info)
        }
    }
    // MARK: 辅助线和吸附

    static let snapDistance: CGFloat = 6     // 离得不到 6 点就吸过去
    // 除了 box 自己，屏幕上看得见的其他盒子现在的位置和大小
    func otherFrames(_ box: Box) -> [NSRect] { boxes.values.filter { $0 !== box && $0.panel.isVisible }.map(\.panel.frame) }
    // f 所在屏幕的可用区域（去掉菜单栏和程序坞）
    func screenRect(_ f: NSRect) -> NSRect {
        (NSScreen.screens.first { $0.frame.intersects(f) } ?? NSScreen.screens[0]).visibleFrame
    }
    // 一组候选的挪动距离里，挑绝对值最小、并且不超过 6 点的那个；一个都没有 → 0（不吸）
    func nearest(_ ds: [CGFloat]) -> CGFloat { ds.filter { abs($0) <= App.snapDistance }.min { abs($0) < abs($1) } ?? 0 }
    // 其他盒子两两之间已有的空隙：vertical = true 看上下摞着的（左右有重叠），false 看左右挨着的（上下有重叠）；只算 0 到 200 点之间的
    func gaps(_ rs: [NSRect], vertical: Bool) -> [(g: CGFloat, a: NSRect, b: NSRect)] {
        var out: [(CGFloat, NSRect, NSRect)] = []
        for a in rs {
            for b in rs where a != b {
                if vertical, a.minX < b.maxX, b.minX < a.maxX, b.minY >= a.maxY, b.minY - a.maxY <= 200 { out.append((b.minY - a.maxY, a, b)) }
                if !vertical, a.minY < b.maxY, b.minY < a.maxY, b.minX >= a.maxX, b.minX - a.maxX <= 200 { out.append((b.minX - a.maxX, a, b)) }
            }
        }
        return out
    }
    // 拖着盒子挪到 f 这个位置时，吸附以后应该在哪里，以及要画的辅助线。按住 ⌘ → 不吸
    //   对齐：box 的左边、中线、右边（上边、中线、下边）对上别的盒子或屏幕可用区域的左边、中线、右边（上边、中线、下边）
    //   等间距：box 和紧挨着的那个盒子之间的空隙，等于别的两个盒子之间已有的空隙
    //   两种都够得着时，对齐优先：先看对齐，对不上任何边或中线，才看等间距
    //   例："其他"和"图片"上下摞着、空隙 20 点；把"文档"拖到"图片"上面、空隙 23 点 → 吸成 20 点，两个空隙里各画一个黄色标记
    func snapMove(_ box: Box, _ raw: NSRect) -> (NSRect, [Line]) {
        if NSEvent.modifierFlags.contains(.command) { return (raw, []) }
        let rs = otherFrames(box), scr = screenRect(raw)
        let all = rs + [scr]
        var f = raw
        var dxs: [CGFloat] = [], dys: [CGFloat] = []
        for r in all {
            for a in [f.minX, f.midX, f.maxX] { for t in [r.minX, r.midX, r.maxX] { dxs.append(t - a) } }
            for a in [f.minY, f.midY, f.maxY] { for t in [r.minY, r.midY, r.maxY] { dys.append(t - a) } }
        }
        let gx = gaps(rs, vertical: false), gy = gaps(rs, vertical: true)
        // 紧挨着的盒子：左右方向看上下有重叠的，取左边最近的一个、右边最近的一个；上下方向同理
        let sideBySide = rs.filter { $0.minY < f.maxY && f.minY < $0.maxY }
        let stacked = rs.filter { $0.minX < f.maxX && f.minX < $0.maxX }
        let leftN = sideBySide.filter { $0.maxX <= f.minX + App.snapDistance }.max { $0.maxX < $1.maxX }
        let rightN = sideBySide.filter { $0.minX >= f.maxX - App.snapDistance }.min { $0.minX < $1.minX }
        let belowN = stacked.filter { $0.maxY <= f.minY + App.snapDistance }.max { $0.maxY < $1.maxY }
        let aboveN = stacked.filter { $0.minY >= f.maxY - App.snapDistance }.min { $0.minY < $1.minY }
        var gdx: [CGFloat] = [], gdy: [CGFloat] = []
        for g in gx {
            if let n = leftN { gdx.append(n.maxX + g.g - f.minX) }
            if let n = rightN { gdx.append(n.minX - g.g - f.maxX) }
        }
        for g in gy {
            if let n = belowN { gdy.append(n.maxY + g.g - f.minY) }
            if let n = aboveN { gdy.append(n.minY - g.g - f.maxY) }
        }
        // 先对齐；对不上（nearest 给 0 并且没有正好对上的）再等间距
        let canAlign = { (ds: [CGFloat]) in ds.contains { abs($0) <= App.snapDistance } }
        f.origin.x += canAlign(dxs) ? nearest(dxs) : nearest(gdx)
        f.origin.y += canAlign(dys) ? nearest(dys) : nearest(gdy)
        return (f, guideLines(f, rs, scr, gx, gy))
    }
    // 改大小拖到 f 时，吸附以后的大小和位置，以及要画的辅助线。按住 ⌘ → 不吸
    //   动的那条边对上别的盒子或屏幕可用区域的边；或者宽、高等于别的盒子的宽、高
    func snapResize(_ box: Box, _ raw: NSRect, left: Bool, right: Bool, bottom: Bool, top: Bool) -> (NSRect, [Line]) {
        if NSEvent.modifierFlags.contains(.command) { return (raw, []) }
        let rs = otherFrames(box), scr = screenRect(raw)
        let all = rs + [scr]
        var (x0, x1, y0, y1) = (raw.minX, raw.maxX, raw.minY, raw.maxY)
        let xe = all.flatMap { [$0.minX, $0.maxX] }, ye = all.flatMap { [$0.minY, $0.maxY] }
        if right { x1 += nearest(xe.map { $0 - x1 } + rs.map { x0 + $0.width - x1 }) }
        if left { x0 += nearest(xe.map { $0 - x0 } + rs.map { x1 - $0.width - x0 }) }
        if top { y1 += nearest(ye.map { $0 - y1 } + rs.map { y0 + $0.height - y1 }) }
        if bottom { y0 += nearest(ye.map { $0 - y0 } + rs.map { y1 - $0.height - y0 }) }
        let f = NSRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        return (f, guideLines(f, rs, scr, [], []))
    }
    // 要画的辅助线：
    //   f 的某条边或中线和别的盒子（或屏幕可用区域）的对上了 → 沿这条线画一条，从两个里靠外的一头画到另一头
    //   f 和旁边盒子的空隙等于别的两个盒子之间的空隙 → 两个空隙中间各画一段，两头带短横
    func guideLines(_ f: NSRect, _ rs: [NSRect], _ scr: NSRect, _ gx: [(g: CGFloat, a: NSRect, b: NSRect)], _ gy: [(g: CGFloat, a: NSRect, b: NSRect)]) -> [Line] {
        var lines: [Line] = []
        let same = { (a: CGFloat, b: CGFloat) in abs(a - b) < 0.5 }
        for r in rs + [scr] {
            for x in [r.minX, r.midX, r.maxX] where [f.minX, f.midX, f.maxX].contains(where: { same($0, x) }) {
                lines.append((CGPoint(x: x, y: min(f.minY, r.minY)), CGPoint(x: x, y: max(f.maxY, r.maxY))))
            }
            for y in [r.minY, r.midY, r.maxY] where [f.minY, f.midY, f.maxY].contains(where: { same($0, y) }) {
                lines.append((CGPoint(x: min(f.minX, r.minX), y: y), CGPoint(x: max(f.maxX, r.maxX), y: y)))
            }
        }
        // 一段空隙的标记：上下空隙画竖线（x 在两个盒子左右重叠部分的中间），左右空隙画横线；两头各一小段短横
        func mark(_ a: NSRect, _ b: NSRect, vertical: Bool) {
            if vertical {
                let x = (max(a.minX, b.minX) + min(a.maxX, b.maxX)) / 2
                lines.append((CGPoint(x: x, y: a.maxY), CGPoint(x: x, y: b.minY)))
                lines.append((CGPoint(x: x - 4, y: a.maxY), CGPoint(x: x + 4, y: a.maxY)))
                lines.append((CGPoint(x: x - 4, y: b.minY), CGPoint(x: x + 4, y: b.minY)))
            } else {
                let y = (max(a.minY, b.minY) + min(a.maxY, b.maxY)) / 2
                lines.append((CGPoint(x: a.maxX, y: y), CGPoint(x: b.minX, y: y)))
                lines.append((CGPoint(x: a.maxX, y: y - 4), CGPoint(x: a.maxX, y: y + 4)))
                lines.append((CGPoint(x: b.minX, y: y - 4), CGPoint(x: b.minX, y: y + 4)))
            }
        }
        for r in rs {
            if r.minX < f.maxX && f.minX < r.maxX {
                let g = r.minY >= f.maxY ? r.minY - f.maxY : f.minY >= r.maxY ? f.minY - r.maxY : -1
                if g > 0, let m = gy.first(where: { same($0.g, g) }) {
                    if r.minY >= f.maxY { mark(f, r, vertical: true) } else { mark(r, f, vertical: true) }
                    mark(m.a, m.b, vertical: true)
                }
            }
            if r.minY < f.maxY && f.minY < r.maxY {
                let g = r.minX >= f.maxX ? r.minX - f.maxX : f.minX >= r.maxX ? f.minX - r.maxX : -1
                if g > 0, let m = gx.first(where: { same($0.g, g) }) {
                    if r.minX >= f.maxX { mark(f, r, vertical: false) } else { mark(r, f, vertical: false) }
                    mark(m.a, m.b, vertical: false)
                }
            }
        }
        return lines
    }

    @objc func toggleQuickHide() { setQuickHidden(!quickHidden) }
    // 藏起来：全部盒子在 0.18 秒里淡出，再收走，桌面上什么都不显示（桌面图标照样藏着）
    // 显示：按现在的文件重新摆出来，再淡入
    // 淡出还没完又双击了一次（要显示）→ 淡出结束时看到已经不藏了，就不收走
    func setQuickHidden(_ v: Bool) {
        guard on else { return }
        quickHidden = v
        let panels = boxes.values.map(\.panel)
        if v {
            NSAnimationContext.runAnimationGroup({ c in
                c.duration = animTime(0.18)
                panels.forEach { $0.animator().alphaValue = 0 }
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.quickHidden else { return }
                    panels.forEach { $0.orderOut(nil); $0.alphaValue = 1 }
                    self.dump()
                }
            })
        } else {
            refresh()
            fadeIn(panels.filter(\.isVisible))
            dump()
        }
    }
    // 放到前面：盒子升到普通窗口上面，本程序到最前面（这样点别的窗口时能知道，好放回去）
    // 放回去：盒子回到桌面那一层
    func setPeek(_ v: Bool) {
        guard on else { return }
        if v && quickHidden { setQuickHidden(false) }
        peeking = v
        for b in boxes.values {
            b.panel.level = v ? .floating : deskLevel
            if b.panel.isVisible { b.panel.orderFrontRegardless() }
        }
        fadeIn(boxes.values.map(\.panel).filter(\.isVisible))
        if v { NSApp.activate(ignoringOtherApps: true) }
        dump()
    }

    // MARK: 菜单栏

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ a: Selector, _ state: Bool = false, key: String = "") {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: key)
            i.keyEquivalentModifierMask = [.control, .option]
            i.target = self
            i.state = state ? .on : .off
            m.addItem(i)
        }
        if !readable { add("没有读桌面的权限，点这里打开", #selector(openPrivacy)); m.addItem(.separator()) }
        add("把盒子放到最前面", #selector(togglePeek), peeking, key: "b")
        add("隐藏全部盒子（双击桌面空白处）", #selector(toggleQuickHide), quickHidden)
        add("新建盒子", #selector(newBox))
        add("新建文件夹盒子…", #selector(newPortal))
        add("用盒子显示桌面", #selector(toggleOn), on)
        add("开机自动启动", #selector(toggleLogin), SMAppService.mainApp.status == .enabled)
        m.addItem(.separator())
        add("退出", #selector(quit))
    }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func openPrivacy() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!) }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }
    @objc func toggleOn() { on ? turnOff() : turnOn() }
    func turnOn() {
        on = true
        quickHidden = false
        refresh()
        if readable { DesktopIcons.hide() }
    }
    func turnOff() {
        if peeking { setPeek(false) }
        on = false
        boxes.values.forEach { $0.panel.orderOut(nil) }
        DesktopIcons.restore()
    }

    // MARK: 盒子

    // 第一次打开时的盒子：放在主屏幕右边两列，每列三格；文件夹占两格
    func defaultBoxes() -> [BoxInfo] {
        let v = (NSScreen.screens.first ?? NSScreen.main!).visibleFrame
        let gap = 20.0, w = min(320, (v.width - gap * 3) / 2).rounded(.down)
        let h = ((v.height - gap * 4) / 3).rounded(.down)
        func at(_ col: Double, _ row: Double, _ rows: Double = 1) -> (Double, Double, Double) {
            let hh = h * rows + gap * (rows - 1)
            return (v.maxX - (gap + w) * col, v.maxY - (gap + h) * row - gap - hh, hh)
        }
        func make(_ k: Kind, _ name: String, _ p: (Double, Double, Double)) -> BoxInfo {
            BoxInfo(id: k.rawValue, name: name, kind: k, x: p.0, y: p.1, w: w, h: p.2)
        }
        return [make(.recent, "最近使用", at(1, 0)), make(.folder, "文件夹", at(1, 1, 2)),
                make(.document, "文档", at(2, 0)), make(.image, "图片", at(2, 1)), make(.other, "其他", at(2, 2))]
    }
    // 换了屏幕以后，标题已经不在任何屏幕里的盒子 → 挪回主屏幕里
    func keepOnScreen() {
        guard let main = NSScreen.screens.first?.visibleFrame else { return }
        for i in saved.boxes.indices {
            let b = saved.boxes[i]
            let bar = NSRect(x: b.x, y: b.y + b.h - Double(titleHeight), width: b.w, height: Double(titleHeight))
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersection(bar).width > 60 }) { continue }
            saved.boxes[i].x = min(max(b.x, main.minX), main.maxX - b.w)
            saved.boxes[i].y = min(max(b.y, main.minY), main.maxY - b.h)
            if let box = boxes[b.id] { box.info = saved.boxes[i]; box.applyFrame() }
        }
        write()
    }
    func write() {
        if let d = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(d, forKey: "saved") }
        dump()
    }
    func save(_ info: BoxInfo) {
        if let i = saved.boxes.firstIndex(where: { $0.id == info.id }) { saved.boxes[i] = info }
        write()
    }
    // 新盒子放在主屏幕里第一个不压着别的盒子的位置（从左上角开始，一列一列找）；都没有空位就放左上角
    func freeSpot() -> NSRect {
        let v = NSScreen.screens.first!.visibleFrame
        let size = NSSize(width: 260, height: 220)
        let used = saved.boxes.filter { boxes[$0.id]?.panel.isVisible ?? false }.map { NSRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h) }
        var spot = NSRect(origin: NSPoint(x: v.minX + 20, y: v.maxY - 20 - size.height), size: size)
        let first = spot
        while used.contains(where: { $0.intersects(spot) }) {
            spot.origin.y -= 20
            if spot.minY < v.minY { spot.origin.y = first.minY; spot.origin.x += 20 }
            if spot.maxX > v.maxX { return first }
        }
        return spot
    }
    @objc func newBox() {
        if !on { turnOn() }
        if quickHidden { setQuickHidden(false) }
        let s = freeSpot()
        let info = BoxInfo(id: UUID().uuidString, name: "新盒子", kind: .custom, x: s.minX, y: s.minY, w: s.width, h: s.height)
        saved.boxes.append(info)
        write()
        refresh()
        boxes[info.id]?.renameBox()
    }
    // 选一个文件夹，在桌面上加一个显示这个文件夹的盒子，盒子的名字就是文件夹的名字
    @objc func newPortal() {
        if !on { turnOn() }
        if quickHidden { setQuickHidden(false) }
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.prompt = "显示在桌面上"
        guard p.runModal() == .OK, let url = p.url else { return }
        let s = freeSpot()
        let info = BoxInfo(id: UUID().uuidString, name: FileManager.default.displayName(atPath: url.path), kind: .portal,
                           x: s.minX, y: s.minY, w: s.width, h: s.height, path: url.path)
        saved.boxes.append(info)
        write()
        refresh()
    }
    func deleteBox(_ id: String) {
        saved.boxes.removeAll { $0.id == id }
        saved.assign = saved.assign.filter { $0.value != id }
        boxes.removeValue(forKey: id)?.panel.orderOut(nil)
        portalWatchers.removeValue(forKey: id)?.cancel()
        write()
        refresh()
    }

    // MARK: 文件

    func onDesktop(_ u: URL) -> Bool { u.deletingLastPathComponent().resolvingSymlinksInPath().path == desktop.path }

    static let docs: Set<String> = ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "rtf", "rtfd", "epub", "md", "csv", "txt"]
    func kind(_ u: URL, _ r: URLResourceValues?) -> Kind {
        if r?.isDirectory == true && r?.isPackage != true { return .folder }
        if App.docs.contains(u.pathExtension.lowercased()) { return .document }
        guard let t = r?.contentType else { return .other }
        if t.conforms(to: .image) { return .image }
        return t.conforms(to: .text) ? .document : .other
    }
    // 名字包含哪个自建盒子的规则关键词（不分大小写）→ 那个盒子的 id；都不包含 → nil
    func ruleBox(_ name: String) -> String? {
        saved.boxes.first { b in b.kind == .custom && (b.rules ?? []).contains { !$0.isEmpty && name.localizedCaseInsensitiveContains($0) } }?.id
    }
    let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentTypeKey, .contentModificationDateKey, .fileSizeKey]
    // 读一个文件夹里的东西（不含隐藏文件）；读不了 → nil
    func read(_ dir: URL) -> [(URL, URLResourceValues?)]? {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: .skipsHiddenFiles) else { return nil }
        return urls.map { ($0, try? $0.resourceValues(forKeys: Set(keys))) }
    }
    func entry(_ u: URL, _ r: URLResourceValues?) -> Entry {
        Entry(url: u, name: FileManager.default.displayName(atPath: u.path), kind: kind(u, r),
              modified: r?.contentModificationDate ?? .distantPast, size: Int64(r?.fileSize ?? 0))
    }
    func sorted(_ list: [Entry], by key: SortKey) -> [Entry] {
        let byName = { (a: Entry, b: Entry) in a.name.localizedStandardCompare(b.name) == .orderedAscending }
        switch key {
        case .name: return list.sorted(by: byName)
        case .date: return list.sorted { $0.modified > $1.modified }
        case .size: return list.sorted { $0.size > $1.size }
        case .kind:
            return list.sorted {
                let a = $0.url.pathExtension.lowercased(), b = $1.url.pathExtension.lowercased()
                return a == b ? byName($0, $1) : a < b
            }
        }
    }
    // 读一遍桌面和每个文件夹盒子的文件夹，把文件分到盒子里；读不了桌面（没有权限）→ 不显示盒子，把桌面图标放回来
    func refresh() {
        guard let items = read(desktop) else {
            readable = false
            boxes.values.forEach { $0.panel.orderOut(nil) }
            DesktopIcons.restore()
            return
        }
        readable = true
        var inode: [String: UInt64] = [:]
        for (u, _) in items { inode[u.lastPathComponent] = (try? FileManager.default.attributesOfItem(atPath: u.path)[.systemFileNumber] as? NSNumber)?.uint64Value }
        // 拖进过盒子的文件不见了：桌面上有编号相同的新名字 → 是改名了，新名字接着用原来的盒子
        for (name, box) in saved.assign where inode[name] == nil {
            guard let old = saved.inode[name], let new = inode.first(where: { $0.value == old && saved.assign[$0.key] == nil })?.key else { continue }
            saved.assign[new] = box
            saved.assign[name] = nil
        }
        saved.inode = inode
        guard on else { write(); return }
        var groups: [String: [Entry]] = [:]
        for (u, r) in items {
            let e = entry(u, r)
            var id = saved.assign[u.lastPathComponent] ?? ruleBox(e.name) ?? e.kind.rawValue
            if !saved.boxes.contains(where: { $0.id == id && $0.kind != .recent && $0.kind != .portal }) { id = Kind.other.rawValue }
            groups[id, default: []].append(e)
        }
        for info in saved.boxes {
            var list: [Entry]
            switch info.kind {
            case .recent: list = recent.filter { FileManager.default.fileExists(atPath: $0.url.path) }
            case .portal:
                let dir = URL(fileURLWithPath: info.path ?? "")
                watchPortal(info.id, dir)
                list = sorted((read(dir) ?? []).map { entry($0.0, $0.1) }, by: info.sort ?? .name)
            default: list = sorted(groups[info.id] ?? [], by: info.sort ?? .name)
            }
            let box = boxes[info.id] ?? Box(info, app: self)
            boxes[info.id] = box
            box.show(list)
            // 全部盒子藏起来了，或者"其他"里没有文件 → 不显示这个盒子
            if quickHidden || (info.kind == .other && list.isEmpty) { box.panel.orderOut(nil) } else if !box.panel.isVisible {
                box.panel.orderFrontRegardless()
                fadeIn([box.panel])
            }
        }
        write()
    }
    // 盯着一个文件夹：里面多了、少了、改名了文件 → 0.3 秒后刷新（一次来很多变化时只刷新一次）
    func watchDir(_ dir: URL) -> DispatchSourceFileSystemObject? {
        let fd = Darwin.open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        s.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.refreshSoon() } }
        s.setCancelHandler { close(fd) }
        s.resume()
        return s
    }
    func watch() { watcher = watchDir(desktop) }
    func watchPortal(_ id: String, _ dir: URL) {
        if portalWatchers[id] == nil, let s = watchDir(dir) { portalWatchers[id] = s }
    }
    func refreshSoon() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
    }

    // 把文件放进 box 这个盒子
    //   文件夹盒子 → 把文件移动或拷贝进那个文件夹
    //   显示桌面的盒子：
    //     文件在别处 → 先移动或拷贝到桌面
    //     再记下它属于这个盒子；如果不记它也会自己进这个盒子（规则或类型对得上）→ 去掉记录
    //   目标文件夹里已有同名的 → 名字后面加 2、3……，不覆盖
    func put(_ urls: [URL], into box: BoxInfo, copy: Bool) {
        let dest = box.kind == .portal ? URL(fileURLWithPath: box.path ?? "") : desktop
        for u in urls {
            var name = u.lastPathComponent
            if u.deletingLastPathComponent().resolvingSymlinksInPath().path != dest.resolvingSymlinksInPath().path {
                let to = freeURL(name, in: dest)
                do {
                    if copy { try FileManager.default.copyItem(at: u, to: to) } else { try FileManager.default.moveItem(at: u, to: to) }
                } catch { NSAlert(error: error).runModal(); continue }
                saved.assign[name] = nil
                name = to.lastPathComponent
            }
            guard box.kind != .portal else { continue }
            let file = desktop.appendingPathComponent(name)
            let r = try? file.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .contentTypeKey])
            let natural = ruleBox(FileManager.default.displayName(atPath: file.path)) ?? kind(file, r).rawValue
            saved.assign[name] = natural == box.id ? nil : box.id
        }
        refresh()
    }
    func freeURL(_ name: String, in dir: URL) -> URL {
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var n = 1
        while true {
            let u = dir.appendingPathComponent(n == 1 ? name : "\(base) \(n)" + (ext.isEmpty ? "" : ".\(ext)"))
            if !FileManager.default.fileExists(atPath: u.path) { return u }
            n += 1
        }
    }
    // 名字没变或是空的 → 不改；新名字已经被别的文件用了 → 系统报错，弹出提示，不覆盖
    func rename(_ u: URL, to name: String) {
        let old = u.lastPathComponent
        guard !name.isEmpty, name != old else { return }
        // 访达里"/"在磁盘上存成":"，这里照做
        let new = name.replacingOccurrences(of: "/", with: ":")
        do { try FileManager.default.moveItem(at: u, to: u.deletingLastPathComponent().appendingPathComponent(new)) } catch { NSAlert(error: error).runModal(); return }
        if onDesktop(u) { saved.assign[new] = saved.assign.removeValue(forKey: old) }
        refresh()
    }

    // MARK: 最近使用

    func startRecent() {
        query.searchScopes = [NSMetadataQueryUserHomeScope]
        query.sortDescriptors = [NSSortDescriptor(key: "kMDItemLastUsedDate", ascending: false)]
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: query, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.query.stop()
                self.recent = self.recentEntries()
                self.refresh()
            }
        }
        // "上次打开时间"变了 Spotlight 不会通知，所以每次有程序切到最前面，过 2 秒重新查一次（打开文件总会切换程序）
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restartSoon() }
        }
        restartRecent()
    }
    func restartSoon() {
        recentWork?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.restartRecent() } }
        recentWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: w)
    }
    func restartRecent() {
        query.stop()
        query.predicate = NSPredicate(format: "kMDItemLastUsedDate >= %@", Date().addingTimeInterval(-7 * 86400) as NSDate)
        query.start()
    }
    // 最多 30 个，最近打开的排最前；不要文件夹、程序、资源库里的文件、隐藏文件和已经不在了的文件
    func recentEntries() -> [Entry] {
        var out: [Entry] = []
        let library = NSHomeDirectory() + "/Library/"
        for i in 0..<query.resultCount {
            guard out.count < 30 else { break }
            guard let m = query.result(at: i) as? NSMetadataItem,
                  let path = m.value(forAttribute: NSMetadataItemPathKey) as? String,
                  let used = m.value(forAttribute: "kMDItemLastUsedDate") as? Date else { continue }
            let tree = m.value(forAttribute: NSMetadataItemContentTypeTreeKey) as? [String] ?? []
            if tree.contains("public.folder") || tree.contains("com.apple.application") { continue }
            if path.hasPrefix(library) || path.contains("/.") || !FileManager.default.fileExists(atPath: path) { continue }
            out.append(Entry(url: URL(fileURLWithPath: path), name: FileManager.default.displayName(atPath: path), kind: .other, modified: .distantPast, date: used))
        }
        return out
    }

    // 测试用：设置里有 dumpPath 时，把一行文字接到"dumpPath.log"这个文件末尾；平时没有这项设置，什么也不做
    static func debug(_ line: String) {
        guard let path = UserDefaults.standard.string(forKey: "dumpPath") else { return }
        let url = URL(fileURLWithPath: path + ".log")
        let data = Data((line + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() } else { try? data.write(to: url) }
    }

    // 测试用：设置里有 dumpPath 时，把每个盒子的位置、设置和每个文件的中心点（以主屏幕左上角为原点）写进那个文件；平时没有这项设置，什么也不做
    func dump() {
        guard let path = UserDefaults.standard.string(forKey: "dumpPath"), let top = NSScreen.screens.first?.frame.maxY else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            var out: [[String: Any]] = []
            for info in saved.boxes {
                guard let b = boxes[info.id], b.panel.isVisible else { continue }
                let f = b.panel.frame
                b.list.layoutSubtreeIfNeeded()
                var items: [String: [Double]] = [:]
                var order: [String] = []
                for (i, e) in b.entries.enumerated() {
                    order.append(e.url.lastPathComponent)
                    guard !b.folded, let a = b.list.layoutAttributesForItem(at: IndexPath(item: i, section: 0)) else { continue }
                    let r = b.panel.convertToScreen(b.list.convert(a.frame, to: nil))
                    items[e.url.lastPathComponent] = [r.midX, top - r.midY]
                }
                out.append(["name": info.name, "id": info.id, "x": f.minX, "y": top - f.maxY, "w": f.width, "h": f.height,
                            "items": items, "order": order, "view": b.mode.rawValue, "folded": b.folded,
                            "level": b.panel.level.rawValue, "locked": info.locked == true, "up": b.up && !b.folded, "color": info.color ?? "",
                            "inScreen": NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -1, dy: -1).contains(f) }])
            }
            if let d = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]) { try? d.write(to: URL(fileURLWithPath: path)) }
        }
    }
}

@main
enum Main {
    @MainActor static func main() {
        let a = CommandLine.arguments
        if a.count == 3, a[1] == "--guard", let pid = pid_t(a[2]) { Guard.run(pid); return }
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
