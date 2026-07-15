import Foundation
import Synchronization
import Testing

@testable import TodoOrDie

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
  TodoOrDie.config(now: { date })
}

@Suite(.serialized)
struct TodoOrDieTests {
  let died: Recorder
  let warned: Recorder

  init() {
    TodoOrDie.reset()
    died = Recorder()
    warned = Recorder()
    TodoOrDie.config(die: died.handler, warn: warned.handler)
  }

  @Test func notDueTodoDoesNothing() {
    timecop(travelTo: civil(2200, 2, 3))

    TodoOrDie("Fix stuff", by: "2200-02-04")

    #expect(died.todos.isEmpty)
    #expect(warned.todos.isEmpty)
  }

  @Test func dueTodoBlowsUp() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: "2200-02-04")

    #expect(died.todos.count == 1)
    #expect(TodoOrDie.dieMessage(for: died.todos[0]) == """
      TODO: "Fix stuff" came due on 2200-02-04. Do it!
      """)
  }

  @Test func exactlyAtDueDateDoesNotBlowUp() {
    timecop(travelTo: civil(2200, 2, 4))

    TodoOrDie("Fix stuff", by: "2200-02-04")

    #expect(died.todos.isEmpty)
  }

  @Test func warnsWhenByNotPassed() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", warnBy: "2200-02-04")

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
    #expect(TodoOrDie.warnMessage(for: warned.todos[0]) == """
      TODO: "Fix stuff". Don't forget!
      """)
  }

  @Test func warnsWithBy() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: "2200-02-05", warnBy: "2200-02-04")

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
    #expect(TodoOrDie.warnMessage(for: warned.todos[0]) == """
      TODO: "Fix stuff" is due on 2200-02-05. Don't forget!
      """)
  }

  @Test func doesntWarnEarly() {
    timecop(travelTo: civil(2200, 2, 3))

    TodoOrDie("Fix stuff", by: "2200-02-05", warnBy: "2200-02-04")

    #expect(died.todos.isEmpty)
    #expect(warned.todos.isEmpty)
  }

  @Test func warnHandlerReceivesDetails() {
    timecop(travelTo: civil(2200, 2, 5))
    let someTime = civil(2200, 2, 6)
    let someEarlierTime = civil(2200, 2, 3)

    TodoOrDie("kaka", by: TodoDate(someTime), warnBy: TodoDate(someEarlierTime))

    #expect(warned.todos.count == 1)
    #expect(warned.todos[0].message == "kaka")
    #expect(warned.todos[0].dueAt == someTime)
    #expect(warned.todos[0].warnAt == someEarlierTime)
  }

  @Test func dieHandlerReceivesDetails() {
    timecop(travelTo: civil(2200, 2, 5))
    let someTime = civil(2200, 2, 4)

    TodoOrDie("kaka", by: TodoOrDie.TodoDate(someTime))

    #expect(died.todos.count == 1)
    #expect(died.todos[0].message == "kaka")
    #expect(died.todos[0].dueAt == someTime)
    #expect(died.todos[0].warnAt == nil)
    #expect(died.todos[0].conditionMet == nil)
  }

  @Test func configAndReset() {
    timecop(travelTo: civil(2200, 2, 5))

    TodoOrDie.reset()
    TodoOrDie.config(die: died.handler)

    TodoOrDie("Fix stuff", by: "2200-02-04")

    // now was reset to the real clock, so a 2200 due date is no longer past
    #expect(died.todos.isEmpty)
  }

  @Test func byStringNotDueDoesNotBlowUp() {
    timecop(travelTo: civil(2100, 2, 4))

    TodoOrDie("Feelin' stringy", by: "2200-02-04")

    #expect(died.todos.isEmpty)
  }

  @Test func dueWhenNoByOrIfIsPassed() {
    TodoOrDie("Check your math")

    #expect(died.todos.count == 1)
  }

  @Test func dueAndIfConditionIsTrueBlowsUp() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Check your math", by: "2200-02-04", if: 2 + 2 == 4)

    #expect(died.todos.count == 1)
  }

  @Test func notDueAndIfConditionIsTrueDoesNotBlowUp() {
    timecop(travelTo: civil(2100, 2, 4))

    TodoOrDie("Check your math", by: "2200-02-04", if: 2 + 2 == 4)

    #expect(died.todos.isEmpty)
  }

  @Test func dueAndIfConditionIsFalseDoesNotBlowUp() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Check your math", by: "2200-02-04", if: 2 + 2 == 5)

    #expect(died.todos.isEmpty)
  }

  @Test func byNotPassedAndIfConditionIsTrueBlowsUp() {
    TodoOrDie("Check your math", if: 2 + 2 == 4)

    #expect(died.todos.count == 1)
    #expect(TodoOrDie.dieMessage(for: died.todos[0]) == """
      TODO: "Check your math" has met the conditions to be acted upon. Do it!
      """)
  }

  @Test func byAndIfConditionBothTruePrintsFullMessage() {
    TodoOrDie("Stuff", by: "1904-02-03", if: true)

    #expect(died.todos.count == 1)
    #expect(TodoOrDie.dieMessage(for: died.todos[0]) == """
      TODO: "Stuff" came due on 1904-02-03 and has met the conditions to be acted upon. Do it!
      """)
  }

  @Test func noConditionPassedPrintsShortMessage() {
    TodoOrDie("Stuff")

    #expect(died.todos.count == 1)
    #expect(TodoOrDie.dieMessage(for: died.todos[0]) == """
      TODO: "Stuff". Do it!
      """)
  }

  @Test func byNotPassedAndIfConditionFalseDoesNotBlowUp() {
    TodoOrDie("Check your math", if: 2 + 2 == 5)

    #expect(died.todos.isEmpty)
  }

  @Test func warnMessageIncludesConditionWhenGiven() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: "2200-02-05", warnBy: "2200-02-04", if: true)

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
    #expect(TodoOrDie.warnMessage(for: warned.todos[0]) == """
      TODO: "Fix stuff" is due on 2200-02-05 and has met the conditions to be acted upon. Don't forget!
      """)
  }

  @Test func warnsWhenDueButConditionNotMet() {
    timecop(travelTo: civil(2200, 2, 4, hour: 12))

    TodoOrDie("Fix stuff", by: "2200-02-03", warnBy: "2200-02-02", if: false)

    #expect(died.todos.isEmpty)
    #expect(warned.todos.count == 1)
  }

  @Test func conditionIsEvaluatedLazily() {
    var evaluated = false
    TodoOrDie("Check the books", if: { evaluated = true; return true }())

    #expect(evaluated)
    #expect(died.todos.count == 1)
  }

  @Test func todoDateParsesIso8601Timestamps() throws {
    let parsed = try #require(TodoOrDie.TodoDate(parsing: "2200-02-04T12:30:00Z"))

    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let components = utc.dateComponents([.year, .month, .day, .hour, .minute], from: parsed.date)
    #expect(components.year == 2200)
    #expect(components.hour == 12)
    #expect(components.minute == 30)
  }

  @Test func todoDateRejectsGarbage() {
    #expect(TodoOrDie.TodoDate(parsing: "not a date") == nil)
  }
}
