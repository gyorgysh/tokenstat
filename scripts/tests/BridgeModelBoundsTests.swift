// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with Models.swift JSONValue.swift FileDiff.swift WorkflowLayering.swift. SessionIdentities.swift. SyntaxKind.swift.
import Foundation
import SwiftUI

// Unrelated UI/cache types are inert. The models and their actual Codable
// implementations, formatting and arithmetic are compiled from production.
enum Theme {
    static let accent = Color.blue, danger = Color.red, secondary = Color.gray
    static let stateIdle = Color.gray, warning = Color.orange
}
struct WorkReference { var itemID: String?; var workspaceID: String }
struct ChatRoutingState: Codable, Sendable, Hashable {}
struct BranchPull: Codable, Sendable, Hashable {}
struct ChatPull: Codable, Sendable, Hashable { init(_ pull: BranchPull) {} }
struct RelayUsage: Codable, Sendable, Hashable {}
struct ChatTimelineEvent: Codable, Sendable, Hashable {}
struct ChatUsageTotals: Codable, Sendable, Equatable {}

@main struct BridgeModelBoundsTests {
    static func main() throws {
        let oldChunk = try JSONDecoder().decode(ChatEventChunk.self, from: Data(#"{"events":[],"nextOffset":10}"#.utf8))
        precondition(!oldChunk.hasMore && !oldChunk.reset)
        let nextChunk = try JSONDecoder().decode(ChatEventChunk.self, from: Data(#"{"events":[],"nextOffset":20,"hasMore":true,"tailCursor":"next"}"#.utf8))
        let chunkRoundtrip = try JSONDecoder().decode(ChatEventChunk.self, from: JSONEncoder().encode(nextChunk))
        precondition(chunkRoundtrip.hasMore && chunkRoundtrip.nextOffset == 20 && chunkRoundtrip.tailCursor == "next")
        let oldPTY = try JSONDecoder().decode(PtySessionInfo.self,
            from: Data(#"{"id":"pty-real","command":"claude","cwd":"/repo","rows":24,"cols":80,"alive":true,"totalBytes":0}"#.utf8))
        precondition(oldPTY.sessionIdentities == nil, "An older host does not invent a backend session ID")
        let newPTY = try JSONDecoder().decode(PtySessionInfo.self,
            from: Data(#"{"id":"pty-real","command":"claude","cwd":"/repo","rows":24,"cols":80,"alive":true,"totalBytes":0,"sessionIdentities":{"entries":[{"backend":"claude","id":"verified-native","status":"current"}],"total":1,"truncated":false}}"#.utf8))
        precondition(newPTY.sessionIdentities?.entries.first?.id == "verified-native")
        let ptyRoundtrip = try JSONDecoder().decode(PtySessionInfo.self, from: JSONEncoder().encode(newPTY))
        precondition(ptyRoundtrip.sessionIdentities == newPTY.sessionIdentities)
        let counters = Counters(inputFresh: .max, output: 1, total: .max,
                                inputTotal: .max, hasUnknown: false)
        assert(counters.workTokens == .max)
        func bucket(_ value: Int64, estimated: Bool = false, unpriced: [String] = []) -> Bucket {
            Bucket(key: "day", counters: counters, events: 1, sessions: 1,
                   valueMicros: value, estimated: estimated, unpricedModels: unpriced)
        }
        let high = [bucket(.max), bucket(1, estimated: true)].totalValue
        assert(high.micros == .max && high.estimated && high.complete)
        let low = [bucket(.min), bucket(-1, unpriced: ["unknown"])].totalValue
        assert(low.micros == .min && !low.complete)
        assert([bucket(12), bucket(-5)].totalValue.micros == 7)
        assert(LocalModel(id: "model", name: "Model", sizeBytes: .max).sizeDescription != nil)
        let hugeInterval = AutomationSchedule(kind: .interval, everySeconds: .max).summary
        assert(hugeInterval.contains(String(UInt64.max / 3600)))

        let decoder = JSONDecoder()
        let legacyProject = try decoder.decode(WorkspaceFolder.self,
            from: Data(#"{"id":"project","name":"Project","path":"/repo","addedAtMs":0,"exists":true}"#.utf8))
        precondition(legacyProject.gitStatusPending == nil && legacyProject.subtitle != nil)
        let quickProject = try decoder.decode(WorkspaceFolder.self,
            from: Data(#"{"id":"project","name":"Project","path":"/repo","addedAtMs":0,"exists":true,"gitStatusPending":true}"#.utf8))
        precondition(quickProject.gitStatusPending == true && quickProject.subtitle == nil,
                     "Pending Git status should not appear as a non-Git project")
        let host = try decoder.decode(SSHHost.self, from: Data(#"{"id":"server","label":"Server","hostname":"example.invalid","port":22,"username":"me","credentialID":"key","jumpHostID":"jump","folderID":"folder","hostKeys":["pin"],"provider":{"kind":"aws","resourceID":"instance"}}"#.utf8))
        assert(host.credentialID == "key" && host.jumpHostID == "jump" && host.folderID == "folder")
        assert(host.provider?.resourceID == "instance")
        assert(host.hostKeys == ["pin"] && host.updatedMs == 0 && host.env.isEmpty)
        let encoded = try JSONEncoder().encode(host)
        let object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        assert(object["credentialId"] as? String == "key" && object["credentialID"] == nil)
        let hostRoundTrip = try decoder.decode(SSHHost.self, from: encoded)
        assert(hostRoundTrip == host)
        let folder = try decoder.decode(SSHFolder.self, from: Data(#"{"id":"folder","name":"Folder","parentID":"parent"}"#.utf8))
        assert(folder.parentID == "parent" && folder.sort == 0 && folder.updatedMs == 0)
        let folderData = try JSONEncoder().encode(folder)
        let folderRoundTrip = try decoder.decode(SSHFolder.self, from: folderData)
        assert(folderRoundTrip == folder)
        print("Bridge model bounds and legacy vault records passed")
    }
}
