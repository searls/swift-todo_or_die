import Foundation
import Synchronization
import Testing

import TodoOrDie

final class Recorder: Sendable {
  private let storage = Mutex<[TodoOrDie.Todo]>([])

  var handler: TodoOrDie.Handler {
    { todo in self.storage.withLock { $0.append(todo) } }
  }

  var todos: [TodoOrDie.Todo] {
    storage.withLock { $0 }
  }
}

private func civil(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
  Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

private func timecop(travelTo date: Date) {
  TodoOrDie.configure(now: { date })
}

@Suite(.serialized)
struct TodoOrDieTests {
  let died: Recorder
  let warned: Recorder

  init() {
    TodoOrDie.reset()
    died = Recorder()
    warned = Recorder()
    TodoOrDie.configure(die: died.handler, warn: warned.handler)
  }

  @Test func notDueTodoDoesNothing() {
    timecop(travelTo: civil(2200, 2, 3))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-04"))

    #expect(died.todos.isEmpty)
    #expect(warned.todos.isEmpty)
  }

  @Test func dueTodoBlowsUp() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-04"))

    #expect(died.todos.count == 1)
    #expect(died.todos[0].dieMessage == """
      TODO: "Fix stuff" came due on 2200-02-04. Do it!
      """)
  }

  @Test func exactlyAtDueDateDoesNotBlowUp() {
    timecop(travelTo: civil(2200, 2, 4))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-04"))

    #expect(died.todos.isEmpty)
  }

  @Test func warnsWhenByNotPassed() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", warnBy: TodoDate("2200-02-04"))

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
    #expect(warned.todos[0].warnMessage == """
      TODO: "Fix stuff". Don't forget!
      """)
  }

  @Test func warnsWithBy() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-05"), warnBy: TodoDate("2200-02-04"))

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
    #expect(warned.todos[0].warnMessage == """
      TODO: "Fix stuff" is due on 2200-02-05. Don't forget!
      """)
  }

  @Test func doesntWarnEarly() {
    timecop(travelTo: civil(2200, 2, 3))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-05"), warnBy: TodoDate("2200-02-04"))

    #expect(died.todos.isEmpty)
    #expect(warned.todos.isEmpty)
  }

  @Test func warnHandlerReceivesDetails() {
    timecop(travelTo: civil(2200, 2, 5))
    let someTime = civil(2200, 2, 6)
    let someEarlierTime = civil(2200, 2, 3)

    TodoOrDie("kaka", by: someTime, warnBy: someEarlierTime)

    #expect(warned.todos.count == 1)
    #expect(warned.todos[0].message == "kaka")
    #expect(warned.todos[0].dueAt == someTime)
    #expect(warned.todos[0].warnAt == someEarlierTime)
  }

  @Test func dieHandlerReceivesDetails() {
    timecop(travelTo: civil(2200, 2, 5))
    let someTime = civil(2200, 2, 4)

    TodoOrDie("kaka", by: someTime)

    #expect(died.todos.count == 1)
    #expect(died.todos[0].message == "kaka")
    #expect(died.todos[0].dueAt == someTime)
    #expect(died.todos[0].warnAt == nil)
    #expect(died.todos[0].conditionMet == nil)
  }

  @Test func configureAndReset() {
    timecop(travelTo: civil(2200, 2, 5))

    TodoOrDie.reset()
    TodoOrDie.configure(die: died.handler)

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-04"))

    // now was reset to the real clock, so a 2200 due date is no longer past
    #expect(died.todos.isEmpty)
  }

  @Test func notDueDateDoesNotBlowUp() {
    timecop(travelTo: civil(2100, 2, 4))

    TodoOrDie("Feelin' datey", by: TodoDate("2200-02-04"))

    #expect(died.todos.isEmpty)
  }

  @Test func dueWhenNoByOrIfIsPassed() {
    TodoOrDie("Check your math")

    #expect(died.todos.count == 1)
  }

  @Test func dueAndIfConditionIsTrueBlowsUp() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Check your math", by: TodoDate("2200-02-04"), if: 2 + 2 == 4)

    #expect(died.todos.count == 1)
  }

  @Test func notDueAndIfConditionIsTrueDoesNotBlowUp() {
    timecop(travelTo: civil(2100, 2, 4))

    TodoOrDie("Check your math", by: TodoDate("2200-02-04"), if: 2 + 2 == 4)

    #expect(died.todos.isEmpty)
  }

  @Test func dueAndIfConditionIsFalseDoesNotBlowUp() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Check your math", by: TodoDate("2200-02-04"), if: 2 + 2 == 5)

    #expect(died.todos.isEmpty)
  }

  @Test func byNotPassedAndIfConditionIsTrueBlowsUp() {
    TodoOrDie("Check your math", if: 2 + 2 == 4)

    #expect(died.todos.count == 1)
    #expect(died.todos[0].dieMessage == """
      TODO: "Check your math" has met the conditions to be acted upon. Do it!
      """)
  }

  @Test func byAndIfConditionBothTruePrintsFullMessage() {
    TodoOrDie("Stuff", by: TodoDate("1904-02-03"), if: true)

    #expect(died.todos.count == 1)
    #expect(died.todos[0].dieMessage == """
      TODO: "Stuff" came due on 1904-02-03 and has met the conditions to be acted upon. Do it!
      """)
  }

  @Test func noConditionPassedPrintsShortMessage() {
    TodoOrDie("Stuff")

    #expect(died.todos.count == 1)
    #expect(died.todos[0].dieMessage == """
      TODO: "Stuff". Do it!
      """)
  }

  @Test func byNotPassedAndIfConditionFalseDoesNotBlowUp() {
    TodoOrDie("Check your math", if: 2 + 2 == 5)

    #expect(died.todos.isEmpty)
  }

  @Test func warnMessageIncludesConditionWhenGiven() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-05"), warnBy: TodoDate("2200-02-04"), if: true)

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
    #expect(warned.todos[0].warnMessage == """
      TODO: "Fix stuff" is due on 2200-02-05 and has met the conditions to be acted upon. Don't forget!
      """)
  }

  @Test func warnsWhenDueButConditionNotMet() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: TodoDate("2200-02-03"), warnBy: TodoDate("2200-02-02"), if: false)

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
  }

  @Test func conditionIsEvaluatedLazily() {
    var evaluated = false
    TodoOrDie("Check the books", if: { evaluated = true; return true }())

    #expect(evaluated)
    #expect(died.todos.count == 1)
  }

  @Test func todoDateParsesDayStringsAsLocalMidnight() {
    #expect(TodoDate("2200-02-04") == civil(2200, 2, 4))
  }

  @Test func todoDateSurvivesDaysWhoseMidnightIsSkippedByDaylightSaving() async {
    // A child process, because the time zone is process-wide state
    await #expect(processExitsWith: .success) {
      setenv("TZ", "Africa/Cairo", 1)
      NSTimeZone.resetSystemTimeZone()
      try #require(TimeZone.current.identifier == "Africa/Cairo")

      // Cairo's clocks jump from 23:59:59 on the 23rd to 01:00 on the 24th
      #expect(TodoDate("2026-04-24") == TodoDate("2026-04-24T01:00:00+03:00"))
    }
  }

  #if DEBUG
    @Test(arguments: ["not a date", "2026-02-30"])
    func malformedTodoDateHaltsDebugBuilds(string: String) async throws {
      let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
        [string = string as String] in
        _ = TodoDate(string)
      }

      let output = String(decoding: try #require(result).standardErrorContent, as: UTF8.self)
      #expect(output.contains("TodoOrDie couldn't parse the date \"\(string)\""))
    }
  #else
    @Test func malformedTodoDateIsOverdueInReleaseBuilds() async {
      await #expect(processExitsWith: .success) {
        #expect(TodoDate("not a date") == .distantPast)
        TodoOrDie("Fix stuff", by: TodoDate("not a date"))
      }
    }
  #endif

  @Test func todoDateParsesIso8601Timestamps() {
    let parsed = TodoDate("2200-02-04T12:30:00Z")

    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let components = utc.dateComponents([.year, .month, .day, .hour, .minute], from: parsed)
    #expect(components.year == 2200)
    #expect(components.hour == 12)
    #expect(components.minute == 30)
  }
}
