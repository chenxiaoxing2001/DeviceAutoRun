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
let folder=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/DeepSeek workspace/自动运行",isDirectory:true)
let file=folder.appendingPathComponent("规则.json")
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
for _ in 0..<2 { let apps=installedApps([]); precondition(apps.contains("/Applications/Fireface USB Settings.app") && !apps.contains(FileManager.default.homeDirectoryForCurrentUser.path+"/Applications/自动运行.app"));print(scan().count,apps.count) }
