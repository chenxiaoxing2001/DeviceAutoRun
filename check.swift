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
    var quit=true
    var ready:Bool {device != nil && !path.isEmpty && (launch || quit)}
}
let folder=Bundle.main.bundleURL.deletingLastPathComponent()
let file=folder.appendingPathComponent("规则.json")
class Model:ObservableObject {
    @Published var devices=scan()
    @Published var note="关闭窗口后仍会在菜单栏运行"
    @Published var rules=[Rule](repeating:Rule(),count:10) {
        didSet {
            for i in rules.indices where oldValue[i].device != rules[i].device || oldValue[i].enabled != rules[i].enabled || oldValue[i].path != rules[i].path || oldValue[i].launch != rules[i].launch {
                active.remove(i)
                misses[i]=0
            }
            do {try JSONEncoder().encode(rules).write(to:file,options:.atomic)}
            catch {note="保存失败 · "+error.localizedDescription}
        }
    }
    var active=Set<Int>()
    var misses=[Int](repeating:0,count:10)
    var opening=Set<String>()
    init(){
        if FileManager.default.fileExists(atPath:file.path){
            if let data=try? Data(contentsOf:file),let saved=try? JSONDecoder().decode([Rule].self,from:data),saved.count==10 {rules=saved}
            else {note="无法读取规则，请检查规则.json"}
        } else if let d=devices.first(where:{$0.kind=="USB" && $0.name.contains("Fireface UC Mac")}) {
            rules[0]=Rule(device:d,path:"/Applications/Fireface USB Settings.app",enabled:true)
        }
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
            NSWorkspace.shared.openApplication(at:u,configuration:.init()){app,error in
                DispatchQueue.main.async {
                    self.opening.remove(p)
                    self.note=error?.localizedDescription ?? "已打开 "+u.lastPathComponent
                    if app != nil && !self.active.contains(i) && self.rules[i].enabled && self.rules[i].path==p && self.rules[i].quit && !self.online(self.rules[i]) {self.close(p)}
                }
            }
        }
        for i in before.subtracting(active) where rules[i].quit {close(rules[i].path)}
    }
    func close(_ p:String){
        guard !active.contains(where:{rules[$0].path==p}),let id=Bundle(path:p)?.bundleIdentifier,id != Bundle.main.bundleIdentifier else{return}
        for app in NSRunningApplication.runningApplications(withBundleIdentifier:id) where app.bundleURL?.resolvingSymlinksInPath().path==URL(fileURLWithPath:p).resolvingSymlinksInPath().path {
            note=app.terminate() ? "已请求退出 "+(app.localizedName ?? p) : "应用拒绝退出"
        }
    }
}
for d in scan(){ print(d.kind,d.name,d.id) }
