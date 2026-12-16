import Foundation

struct LoginItem {
    let directory: URL
    let app: URL
    static let current = LoginItem(
        directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents"),
        app: Bundle.main.bundleURL)
    private let label = "local.cxx.DeviceAutoRun"
    var file: URL { directory.appendingPathComponent(label + ".plist") }
    var enabled: Bool { FileManager.default.fileExists(atPath:file.path) }
    func set(_ on: Bool) throws {
        let fm = FileManager.default
        if enabled {
            if on {return}
            let data = try Data(contentsOf:file)
            guard let item = try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
                  item["Label"] as? String == label,
                  let args = item["ProgramArguments"] as? [String], args.last == "--login",
                  args.first == "/usr/bin/open" else {throw CocoaError(.fileReadCorruptFile)}
            try fm.removeItem(at:file)
        } else if on {
            let installed = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/自动运行.app")
            let target = Bundle(url:installed)?.bundleIdentifier == label ? installed : app
            let item:[String:Any] = ["Label":label,"RunAtLoad":true,"LimitLoadToSessionType":"Aqua",
                "ProgramArguments":["/usr/bin/open","-g",target.path,"--args","--login"]]
            let data = try PropertyListSerialization.data(fromPropertyList:item,format:.xml,options:0)
            try fm.createDirectory(at:directory,withIntermediateDirectories:true)
            try data.write(to:file,options:.withoutOverwriting)
        }
    }
}
let test = LoginItem(directory:URL(fileURLWithPath:".tests").appendingPathComponent(UUID().uuidString),app:LoginItem.current.app)
try test.set(true)
precondition(test.enabled)
let a=try NSDictionary(contentsOf:test.file,error:())
precondition(a["Label"] as? String == "local.cxx.DeviceAutoRun")
precondition((a["ProgramArguments"] as? [String])?.last == "--login")
try test.set(false)
precondition(!test.enabled)
try FileManager.default.removeItem(at:test.directory)
print("OK")
