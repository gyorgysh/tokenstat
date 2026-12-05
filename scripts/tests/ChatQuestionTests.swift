// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with ChatQuestion.swift ChatDisplayItem.swift ChatTranscriptFold.swift using swiftc -parse-as-library, then run.
import Foundation

// Two models from Bridge/Models.swift, cut to what a row needs.
struct ChatAttachment: Hashable { var id: String }
struct ChatApproval: Hashable { var id: String }

@main
struct ChatQuestionTests {
    static func require(_ condition: Bool, _ message: String) {
        precondition(condition, message)
    }

    static func main() {
        let fence = "```tokenstat-question"
        let block = "\(fence)\n{\"question\":\"Which database?\",\"options\":[\"A\",\"B\"]}\n```"

        require(ChatQuestionText.stripping("Plain reply.") == "Plain reply.", "text without a block is untouched")
        let plan = "```tokenstat-plan\n{\"steps\":[{\"step\":\"Read\",\"status\":\"in_progress\"}]}\n```"
        require(ChatQuestionText.stripping("Working.\n\(plan)\nDone.") == "Working.\nDone.", "a plan block is hidden from the reply")
        require(ChatQuestionText.stripping("Working now. \(plan)\nDone.") == "Working now.\nDone.",
                "an inline opening fence still hides a valid plan")
        require(ChatQuestionText.stripping("```tokenstat-plan {\"steps\":[{\"step\":\"Same\",\"status\":\"pending\"}]}\n```\nAfter.") == "After.",
                "JSON on the opening line is still hidden")
        require(ChatQuestionText.stripping("```tokenstat-plan\n{\"steps\":[{\"step\":\"Tail\",\"status\":\"completed\"}]}```\nDone.") == "Done.",
                "closing ticks on the JSON line are still hidden")
        require(ChatQuestionText.stripping("Before. ```tokenstat-plan {\"steps\":[{\"step\":\"One\",\"status\":\"completed\"}]}```\nAfter.") == "Before.\nAfter.",
                "a one-line plan fence is still hidden")
        require(ChatQuestionText.stripping("```tokenstat-plan\n{\"steps\":[{\"step\":\"Validate\",\"status\":\"completed\"}]}\n```Yes, done.") == "Yes, done.",
                "a closing fence glued to prose still hides a valid plan")
        require(ChatQuestionText.stripping("```tokenstat-plan\n{\"steps\":[{\"step\":\"Validate\",\"status\":\"completed\"}]}\n  ```Yes, done.") == "Yes, done.",
                "an indented glued closing fence still hides a valid plan")
        require(ChatQuestionText.stripping("\(fence)\n{\"question\":\"Ship?\"}\n```Yes, shipping.") == "Yes, shipping.",
                "a glued question fence keeps the trailing prose")
        // Captured from Grok: the next plan opens on the last one's closing line.
        let glued = "Starting.\n\n\(plan)```tokenstat-plan\n{\"steps\":[{\"step\":\"Read\",\"status\":\"completed\"}]}\n```\nDone."
        require(ChatQuestionText.stripping(glued) == "Starting.\n\nDone.",
                "a plan glued to the last closing fence is hidden too: \(ChatQuestionText.stripping(glued))")
        require(ChatQuestionText.stripping("Starting.\n\(plan)```tokenstat-plan\n{\"steps\":[") == "Starting.",
                "a glued plan still streaming is cut from its opening")
        // Captured from Cursor: the first plan closes and the next opens on
        // the same line with prose between the fences.
        let chained = "A.\n```tokenstat-plan\n{\"steps\":[{\"step\":\"A\",\"status\":\"completed\"}]}\n```Next works.```tokenstat-plan\n{\"steps\":[{\"step\":\"B\",\"status\":\"in_progress\"}]}\n```\nDone."
        require(ChatQuestionText.stripping(chained) == "A.\nNext works.\nDone.",
                "a plan reopened after prose on its closing line is hidden too: \(ChatQuestionText.stripping(chained))")
        require(ChatQuestionText.stripping("Before. ```tokenstat-plan {\"steps\":[{\"step\":\"A\",\"status\":\"completed\"}]}``` mid ```tokenstat-plan {\"steps\":[{\"step\":\"B\",\"status\":\"completed\"}]}``` after") == "Before.\nmid\nafter",
                "two one-line plans sharing lines are both hidden")
        require(ChatQuestionText.stripping("\(plan.dropLast(3))``````\nprose") == "prose",
                "a bare run of ticks only closes")
        require(ChatQuestionText.stripping("```tokenstat-plan\nnot json\n```", streaming: false).contains("not json"),
                "a broken plan block stays readable")
        require(ChatQuestionText.stripping("```tokenstat-plan\n{\"question\":\"Q?\"}\n```", streaming: false).contains("question"),
                "a plan block without steps is not hidden")
        require(ChatQuestionText.stripping("Before:\n\(block)\nGoing with A.") == "Before:\nGoing with A.",
                "a finished block leaves the prose on either side")
        require(ChatQuestionText.stripping("Before:\n\(fence)\n{\"question\":\"Wh") == "Before:",
                "a block still streaming is cut from its opening line")
        require(ChatQuestionText.stripping("\(block)") == "", "a reply that is only a question has no prose")
        require(ChatQuestionText.stripping(block.replacingOccurrences(of: "\n", with: "\r\n")) == "",
                "CRLF fences match the host scanner")
        for padding in [String(repeating: "x", count: 64 * 1024), String(repeating: "é", count: 32 * 1024)] {
            let oversized = "\(fence)\n{\"question\":\"Q\",\"extra\":\"\(padding)\"}\n```"
            require(ChatQuestionText.stripping(oversized) == oversized, "host-rejected blocks stay readable, bounded by UTF-8 bytes")
        }
        let prefix = #"{"question":"Q","extra":""#
        let suffix = #""}"#
        for extra in [0, 1] {
            let body = prefix + String(repeating: "x", count: 64 * 1024 - 1 - prefix.utf8.count - suffix.utf8.count + extra) + suffix
            let edge = "\(fence)\n\(body)\n```"
            require(ChatQuestionText.stripping(edge) == (extra == 0 ? "" : edge), "the body limit includes its closing newline")
        }
        require(ChatQuestionText.stripping("Run:\n```sh\nls\n```") == "Run:\n```sh\nls\n```",
                "ordinary code blocks stay")
        let prose = "Use ```tokenstat-question carefully.\nStill prose.\n```\nAfter."
        require(ChatQuestionText.stripping(prose) == prose,
                "prose after the language tag is not a block")
        require(ChatQuestionText.stripping("  \(fence)\n{\"question\":\"Pick?\"}\n  ```\nafter") == "after", "indented fences count")
        for body in ["{}", "broken JSON", "{\"question\":42}", "{\"question\":\" \"}"] {
            let invalid = "\(fence)\n\(body)\n```"
            require(ChatQuestionText.stripping(invalid) == invalid, "a malformed question stays readable")
        }
        let unfinished = "\(fence)\n{\"question\":\"Wh"
        let abandoned = "\(fence)\n" + String(repeating: "x", count: 64 * 1024 + 1)
        require(ChatQuestionText.endsInsideBlock(unfinished), "a partial question keeps the text row open")
        require(!ChatQuestionText.endsInsideBlock(abandoned), "an oversized question releases the text row")
        require(!ChatQuestionText.endsInsideBlock(glued), "completed adjacent plans release the text row")
        require(ChatQuestionText.stripping(abandoned) == abandoned, "an oversized unclosed block remains readable")
        require(ChatQuestionText.stripping(abandoned + "\n" + block) == abandoned,
                "an abandoned block must not hide a later valid question")
        require(ChatQuestionText.stripping(unfinished, streaming: false) == unfinished, "an interrupted reply stays readable")

        let question = ChatQuestion(id: "q1", question: "Q", options: [], multiple: false,
                                    defaultAnswer: nil, blocking: true)
        require(!question.isAnswered, "a new question is open")
        let row = ChatDisplayItem(id: "question-q1", kind: .question(question))
        require(row.questionID == "q1", "a question row names its question")
        require(ChatDisplayItem(id: "u", kind: .user("hi")).questionID == nil, "other rows name none")
        print("ChatQuestionTests passed")
    }
}
