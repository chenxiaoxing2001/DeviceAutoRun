import Foundation
extension UserDefaults {
    @objc dynamic var hideMenuIcon:Bool {bool(forKey:"hideMenuIcon")}
}
let d=UserDefaults(suiteName:"local.cxx.HideTest."+UUID().uuidString)!
var states=[Bool]()
let token=d.observe(\.hideMenuIcon,options:[.initial,.new]){obj,_ in states.append(obj.hideMenuIcon)}
d.set(true,forKey:"hideMenuIcon")
d.set(false,forKey:"hideMenuIcon")
print(states)
