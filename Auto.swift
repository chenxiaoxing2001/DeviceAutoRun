import SwiftUI
import IOKit
import CoreAudio
import SystemConfiguration
import UniformTypeIdentifiers

struct Device: Codable, Identifiable, Equatable {
    let kind:String, name:String, id:String
}
let icons = ["USB":"cable.connector","输入设备":"keyboard","显示器":"display","音频":"hifispeaker","网络":"network"]
func scan() -> [Device] {
    var list=[String:Device]()
    func add(_ k:String,_ n:String,_ key:String){
        let id=k+key
        list[id]=Device(kind:k,name:n,id:id)
    }
    for type in ["IOUSBHostDevice","IOHIDDevice"] {
        var it:io_iterator_t=0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching(type),&it)==0 else {continue}
        defer {IOObjectRelease(it)}
        while true {
            let obj=IOIteratorNext(it)
            if obj==0 {break}
            defer {IOObjectRelease(obj)}
            func prop(_ key:String)->String {
                guard let v=IORegistryEntryCreateCFProperty(obj,key as CFString,nil,0)?.takeRetainedValue() else{return ""}
                return String(describing:v)
            }
            let usb=type=="IOUSBHostDevice"
            let name=prop(usb ? "USB Product Name":"Product")
            if name.isEmpty {continue}
            let serial=prop(usb ? "USB Serial Number":"SerialNumber")
            add(usb ? "USB":"输入设备",name,name+"|"+serial)
        }
    }
    for s in NSScreen.screens {
        if let num=s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let uuid=CGDisplayCreateUUIDFromDisplayID(num.uint32Value)?.takeRetainedValue(){
            add("显示器",s.localizedName,CFUUIDCreateString(nil,uuid) as String)
        }
    }
    var addr=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDevices,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
    var size:UInt32=0
    if AudioObjectGetPropertyDataSize(1,&addr,0,nil,&size)==0 && size>0 {
        var ids=[AudioDeviceID](repeating:0,count:Int(size)/4)
        if AudioObjectGetPropertyData(1,&addr,0,nil,&size,&ids)==0 {
            for id in ids.prefix(Int(size)/4) {
                func value(_ sel:UInt32)->String? {
                    var a=addr
                    a.mSelector=sel
                    var v:Unmanaged<CFString>?
                    var len=UInt32(MemoryLayout.size(ofValue:v))
                    guard AudioObjectGetPropertyData(id,&a,0,nil,&len,&v)==0 else{return nil}
                    return v?.takeRetainedValue() as String?
                }
                if let name=value(kAudioObjectPropertyName),let uid=value(kAudioDevicePropertyDeviceUID){add("音频",name,uid)}
            }
        }
    }
    for i in SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? [] {
        if let b=SCNetworkInterfaceGetBSDName(i) as String?, let n=SCNetworkInterfaceGetLocalizedDisplayName(i) as String?, if_nametoindex(b)>0 {
            add("网络",n+" · "+b,b)
        }
    }
    return list.values.sorted{$0.name < $1.name}
}
struct Rule:Codable {
    var device:Device?
    var path=""
    var enabled=false
    var launch=true
    var hide:Bool? = nil
    var quit=true
    var ready:Bool {device != nil && !path.isEmpty && (launch || quit)}
}
let rulesKey="DeviceRules.v1"
func installedApps(_ extra:[String])->[String] {
    let fm=FileManager.default
    var paths=Set(extra.filter{!$0.isEmpty})
    for root in ["/Applications","/System/Applications",fm.homeDirectoryForCurrentUser.path+"/Applications"] {
        guard let files=fm.enumerator(at:URL(fileURLWithPath:root),includingPropertiesForKeys:nil,options:[.skipsHiddenFiles,.skipsPackageDescendants]) else {continue}
        for case let u as URL in files where u.pathExtension.lowercased()=="app" {
            paths.insert(u.path)
        }
    }
    return paths.filter{ p in
        guard fm.fileExists(atPath:p),let id=Bundle(path:p)?.bundleIdentifier else{return false}
        return id != "local.cxx.DeviceAutoRun"
    }.sorted{ ($0 as NSString).lastPathComponent.localizedStandardCompare(($1 as NSString).lastPathComponent) == .orderedAscending }
}
class Model:ObservableObject {
    @Published var apps=[String]()
    @Published var refreshing=false
    func refresh(){
        guard !refreshing else{return}
        refreshing=true
        devices=scan()
        let extra=rules.map{$0.path}
        DispatchQueue.global(qos:.userInitiated).async {
            let results=installedApps(extra)
            DispatchQueue.main.async {
                self.apps=results
                self.refreshing=false
                self.note="已刷新 · \(self.devices.count) 个设备 · \(results.count) 个应用"
            }
        }
    }
    @Published var devices=scan()
    @Published var note="关闭窗口后仍会在菜单栏运行"
    @Published var rules=[Rule](repeating:Rule(),count:10) {
        didSet {
            for i in rules.indices where oldValue[i].device != rules[i].device || oldValue[i].enabled != rules[i].enabled || oldValue[i].path != rules[i].path || oldValue[i].launch != rules[i].launch {
                active.remove(i)
                misses[i]=0
            }
            do {UserDefaults.standard.set(try JSONEncoder().encode(rules),forKey:rulesKey)}
            catch {note="保存失败 · "+error.localizedDescription}
        }
    }
    var active=Set<Int>()
    var misses=[Int](repeating:0,count:10)
    var opening=Set<String>()
    init(){
        let saved=UserDefaults.standard.data(forKey:rulesKey)
        let preset=Bundle.main.url(forResource:"DefaultRules",withExtension:"json")
        if let data=saved ?? preset.flatMap({try? Data(contentsOf:$0)}),
           let decoded=try? JSONDecoder().decode([Rule].self,from:data), decoded.count==10 {
            rules=decoded
            if saved==nil {UserDefaults.standard.set(data,forKey:rulesKey)}
        } else {
            note="无法读取保存的规则或内置配置"
            return
        }
        refresh()
        Timer.scheduledTimer(withTimeInterval:2,repeats:true){ [weak self] _ in self?.tick() }
    }
    func online(_ r:Rule)->Bool {devices.contains{$0.id==r.device?.id}}
    func tick(){
        let now=scan()
        if now != devices {devices=now}
        let before=active
        for (i,r) in rules.enumerated() where r.enabled && r.ready {
            if online(r){active.insert(i);misses[i]=0}
            else if active.contains(i){misses[i]+=1;if misses[i]>=2 {active.remove(i)}}
        }
        for i in active.subtracting(before) where rules[i].launch {
            let p=rules[i].path
            let u=URL(fileURLWithPath:p)
            guard let id=Bundle(url:u)?.bundleIdentifier,id != Bundle.main.bundleIdentifier else {note="找不到有效应用 · "+u.lastPathComponent;continue}
            if !NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty || opening.contains(p){continue}
            opening.insert(p)
            let config=NSWorkspace.OpenConfiguration()
            let background=rules[i].hide == true
            config.hides=background
            config.activates = !background
            NSWorkspace.shared.openApplication(at:u,configuration:config){app,error in
                DispatchQueue.main.async {
                    self.opening.remove(p)
                    if background, let target=app, target.bundleURL?.resolvingSymlinksInPath().path == u.resolvingSymlinksInPath().path {
                        self.hideOnceReady(target, attempt:0)
                    }
                    self.note=error?.localizedDescription ?? "已打开 "+u.lastPathComponent
                    if app != nil && !self.active.contains(i) && self.rules[i].enabled && self.rules[i].path==p && self.rules[i].quit && !self.online(self.rules[i]) {self.close(p)}
                }
            }
        }
        for i in before.subtracting(active) where rules[i].quit {close(rules[i].path)}
    }
    func hideOnceReady(_ target:NSRunningApplication, attempt:Int){
        guard !target.isTerminated && !target.isHidden else{return}
        if target.isFinishedLaunching {
            if !target.hide(){note="无法隐藏 "+(target.localizedName ?? "应用")}
        } else if attempt < 40 {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.25){self.hideOnceReady(target,attempt:attempt+1)}
        } else {note="应用启动超时，请检查窗口是否已隐藏"}
    }
    func close(_ p:String){
        guard !active.contains(where:{rules[$0].path==p}),let id=Bundle(path:p)?.bundleIdentifier,id != Bundle.main.bundleIdentifier else{return}
        for app in NSRunningApplication.runningApplications(withBundleIdentifier:id) where app.bundleURL?.resolvingSymlinksInPath().path==URL(fileURLWithPath:p).resolvingSymlinksInPath().path {
            note=app.terminate() ? "已请求退出 "+(app.localizedName ?? p) : "应用拒绝退出"
        }
    }
}
struct Slot:View {
    @ObservedObject var model:Model
    let index:Int
    @Binding var r:Rule
    func choose(){
        let panel=NSOpenPanel()
        panel.directoryURL=URL(fileURLWithPath:"/Applications")
        panel.allowedContentTypes=[.applicationBundle]
        if panel.runModal() == .OK,let u=panel.url,let id=Bundle(url:u)?.bundleIdentifier,id != Bundle.main.bundleIdentifier {
            r.path=u.path
        }
    }
    var body:some View {
        HStack(spacing:14){
            Text(String(format:"%02d",index+1)).font(.system(.body,design:.rounded).bold()).foregroundStyle(.secondary)
            Menu {
                ForEach(icons.keys.sorted(),id:\.self){k in
                    Menu {
                        ForEach(model.devices.filter{$0.kind==k}){d in
                            Button(d.name+(r.device==d ? "  ✓":"")){r.device=d}
                        }
                    } label:{Label(k,systemImage:icons[k]!)}
                }
            } label:{
                HStack {
                    Image(systemName:icons[r.device?.kind ?? ""] ?? "plus.circle").foregroundStyle(Color.accentColor)
                    VStack(alignment:.leading){
                        Text(r.device?.name ?? "选择设备").lineLimit(1)
                        if let d=r.device {
                            Text(d.kind+" · "+(model.online(r) ? "已连接":"已断开")).font(.caption).foregroundStyle(model.online(r) ? Color.green:Color.secondary)
                        }
                    }
                    Spacer()
                }
            }.menuStyle(.borderlessButton).frame(width:220)
            Image(systemName:"arrow.right").foregroundStyle(.tertiary)
            Menu {
                Button("浏览其他位置…",action:choose)
                Divider()
                ForEach(model.apps,id:\.self){path in
                    Button((path==r.path ? "✓  ":"")+URL(fileURLWithPath:path).deletingPathExtension().lastPathComponent){r.path=path}
                        .help(path)
                }
            } label:{
                HStack {
                    if !r.path.isEmpty {
                        Image(nsImage:NSWorkspace.shared.icon(forFile:r.path)).resizable().frame(width:28,height:28)
                    } else {Image(systemName:"app.dashed")}
                    Text(r.path.isEmpty ? "选择应用":URL(fileURLWithPath:r.path).deletingPathExtension().lastPathComponent).lineLimit(1)
                    Spacer()
                }.contentShape(Rectangle())
            }.menuStyle(.borderlessButton).help(r.path.isEmpty ? "选择应用":r.path)
            Toggle("接入打开",isOn:$r.launch).disabled(!r.quit)
            Toggle("打开后隐藏",isOn:Binding(get:{r.hide ?? false},set:{r.hide=$0}))
                .disabled(!r.launch).help("自动启动时隐藏应用窗口，保留后台运行。已运行的应用不受影响。")
            Toggle("断开退出",isOn:$r.quit).disabled(!r.launch)
            Toggle("启用",isOn:$r.enabled).labelsHidden().toggleStyle(.switch).disabled(!r.ready)
            Button {r=Rule()} label:{Image(systemName:"trash")}.buttonStyle(.plain).foregroundStyle(.secondary).disabled(r.device==nil && r.path.isEmpty).help("清空槽位")
        }.padding(.horizontal,16).frame(height:56)
        .background(.regularMaterial,in:RoundedRectangle(cornerRadius:17))
        .overlay(RoundedRectangle(cornerRadius:17).stroke(.white.opacity(0.23)))
    }
}
struct Panel:View {
    @State private var login = LoginItem.current.enabled
    @State private var loginError = ""
    private func changeLogin(_ value:Bool) {
        do { try LoginItem.current.set(value) }
        catch { loginError = error.localizedDescription }
        login = LoginItem.current.enabled
    }
    @AppStorage("hideMenuIcon") var hidden=false
    @ObservedObject var m:Model
    var body:some View {
        VStack(spacing:12){
            HStack {
                Image(systemName:"bolt.circle.fill").font(.largeTitle).foregroundStyle(.blue)
                Text("自动运行").font(.title.bold())
                Spacer()
                Button(action:m.refresh){
                    Label(m.refreshing ? "正在刷新…":"刷新设备和应用",systemImage:"arrow.clockwise")
                }.keyboardShortcut("r",modifiers:.command).disabled(m.refreshing)
                Text("已启用  \(m.rules.filter{$0.enabled}.count) / 10").font(.headline).padding(10).background(.thinMaterial,in:Capsule())
            }
            ScrollView {
                VStack(spacing:8){
                    ForEach(0..<10,id:\.self){i in Slot(model:m,index:i,r:$m.rules[i])}
                }
            }
            HStack{
                Text(m.note)
                Spacer()
                Text("仅请求正常退出，手动打开的应用也会收到退出请求")
            }.font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                Toggle("开机自启",isOn:Binding(get:{login},set:changeLogin))
                    .toggleStyle(.switch)
                    .help("下次登录 Mac 时在后台启动，关闭不会中断本次运行")
                    .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in login=LoginItem.current.enabled}
                    .alert("无法更改开机自启",isPresented:Binding(get:{!loginError.isEmpty},set:{if !$0 {loginError=""}})){
                        Button("好"){loginError=""}
                    } message:{ Text(loginError) }
                Divider().frame(height:18)
                Toggle("隐藏菜单栏图标",isOn:$hidden).toggleStyle(.switch)
                Text("关闭窗口后继续运行，双击「自动运行」可重新打开主页。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("退出自动运行"){NSApp.terminate(nil)}
                Text("v" + (Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .help("构建号 " + (Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"))
            }
        }.padding(20).frame(minWidth:1000,minHeight:490)
        .background(LinearGradient(colors:[.cyan.opacity(0.18),.blue.opacity(0.06),.purple.opacity(0.13)],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
}
@MainActor final class Controller:NSObject,NSApplicationDelegate {
    private var model:Model!
    private var window:NSWindow?
    private var item:NSStatusItem?
    private var observation:NSKeyValueObservation?
    func applicationDidFinishLaunching(_ notification:Notification){
        model=Model()
        observation=UserDefaults.standard.observe(\.hideMenuIcon,options:[.initial,.new]){ [weak self] _,_ in
            DispatchQueue.main.async { self?.updateMenu() }
        }
        if !CommandLine.arguments.contains("--login"){present()}
    }
    func updateMenu(){
        if UserDefaults.standard.hideMenuIcon {
            if let item {NSStatusBar.system.removeStatusItem(item)}
            item=nil
        } else if item==nil {
            let status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
            status.button?.image=NSImage(systemSymbolName:"bolt.circle",accessibilityDescription:"自动运行")
            let menu=NSMenu()
            menu.addItem(withTitle:"显示自动运行",action:#selector(present),keyEquivalent:"").target=self
            menu.addItem(.separator())
            menu.addItem(withTitle:"退出自动运行",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q").target=NSApp
            status.menu=menu
            item=status
        }
    }
    @objc func present(){
        if window==nil {
            let w=NSWindow(contentRect:NSMakeRect(0,0,1060,800),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            w.title="自动运行"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent=true
            w.isReleasedWhenClosed=false
            w.contentView=NSHostingView(rootView:Panel(m:model).padding(.top,12))
            w.setContentSize(NSSize(width:1060,height:800))
            w.center()
            window=w
        }
        NSApp.activate(ignoringOtherApps:true)
        if window?.isMiniaturized==true {window?.deminiaturize(nil)}
        window?.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        present()
        return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
}
extension UserDefaults {
    @objc dynamic var hideMenuIcon:Bool {bool(forKey:"hideMenuIcon")}
}
@main struct Auto {
    @MainActor static func main(){
        let app=NSApplication.shared
        let controller=Controller()
        app.delegate=controller
        withExtendedLifetime(controller){app.run()}
    }
}
