import Foundation

@main
struct IdentityCheck {
  static func main() throws {
    let args = CommandLine.arguments
    let manifest =
      try JSONSerialization.jsonObject(with: Data(contentsOf: URL(filePath: args[1])))
      as! [String: Any]
    let expected = RomfsIdentity.parse(manifest["romfs_identity"] as! String)
    let actual = RomfsIdentity.ofImage(at: URL(filePath: args[2]))
    precondition(expected != nil && expected == actual, "Wrong RomFS")
    precondition(RomfsIdentity.ofImage(at: URL(filePath: args[1])) == nil)
    print("PASS: matching RomFS header and index, invalid file rejected")
  }
}
