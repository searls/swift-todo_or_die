import Foundation
import Synchronization
import os

public typealias TodoDate = TodoOrDie.TodoDate

/// A Swift port of the `todo_or_die` Ruby gem.
///
/// Mark a TODO anywhere in your code:
///
///     TodoOrDie("delete this after the JS app has propagated", by: "2026-08-01")
///
/// Nothing happens until the due date passes, at which point the default `die`
/// handler stops the program in debug builds (and logs a fault in release
/// builds) until someone deals with it.
public struct TodoOrDie: Sendable {
  /// Everything known about a TODO at the moment a `die` or `warn` handler is invoked.
  public struct Todo: Sendable {
    public let message: String
    public let dueAt: Date?
    public let warnAt: Date?
    /// The result of the `if:` condition, or `nil` if no condition was given.
    public let conditionMet: Bool?
  }

  /// A date that can be written as a `Date` or a string literal like `"2026-08-01"`
  /// (interpreted as local midnight) or a full ISO 8601 timestamp.
  public struct TodoDate: ExpressibleByStringLiteral, Sendable {
    public let date: Date

    public init(_ date: Date) {
      self.date = date
    }

    public init?(parsing string: String) {
      guard let date = Self.parse(string) else { return nil }
      self.date = date
    }

    public init(stringLiteral value: String) {
      guard let date = Self.parse(value) else {
        preconditionFailure(
          "TodoOrDie couldn't parse the date \"\(value)\" (expected \"yyyy-MM-dd\" or an ISO 8601 timestamp)"
        )
      }
      self.date = date
    }

    private static func parse(_ string: String) -> Date? {
      let dayFormatter = DateFormatter()
      dayFormatter.locale = Locale(identifier: "en_US_POSIX")
      dayFormatter.timeZone = .current
      dayFormatter.dateFormat = "yyyy-MM-dd"
      if let date = dayFormatter.date(from: string) {
        return date
      }
      let iso = ISO8601DateFormatter()
      if let date = iso.date(from: string) {
        return date
      }
      iso.formatOptions.insert(.withFractionalSeconds)
      return iso.date(from: string)
    }
  }

  public typealias Handler = @Sendable (Todo) -> Void
  public typealias Clock = @Sendable () -> Date

  public struct Configuration: Sendable {
    public var die: Handler
    public var warn: Handler
    public var now: Clock

    static let `default` = Configuration(
      die: { todo in
        let text = dieMessage(for: todo)
        #if DEBUG
          fatalError(text)
        #else
          logger.fault("\(text, privacy: .public)")
        #endif
      },
      warn: { todo in
        let text = warnMessage(for: todo)
        print(text)
        logger.warning("\(text, privacy: .public)")
      },
      now: { Date() }
    )
  }

  private static let logger = Logger(subsystem: "todo_or_die", category: "TODO")
  private static let configuration = Mutex<Configuration>(.default)

  /// Replaces any of the current `die`, `warn`, or `now` hooks. Omitted
  /// parameters are left as-is (mirroring the Ruby gem's merging `config`).
  public static func config(
    die: Handler? = nil,
    warn: Handler? = nil,
    now: Clock? = nil
  ) {
    configuration.withLock {
      if let die { $0.die = die }
      if let warn { $0.warn = warn }
      if let now { $0.now = now }
    }
  }

  /// Restores the default `die`, `warn`, and `now` hooks.
  public static func reset() {
    configuration.withLock { $0 = .default }
  }

  /// The main event. Declares a TODO that dies when `by` has passed and/or
  /// `if` is true, and warns once `warnBy` has passed.
  @discardableResult
  public init(
    _ message: String,
    by dueAt: TodoDate? = nil,
    warnBy warnAt: TodoDate? = nil,
    if condition: @autoclosure () -> Bool
  ) {
    Self.check(message: message, dueAt: dueAt?.date, warnAt: warnAt?.date, conditionMet: condition())
  }

  @discardableResult
  public init(
    _ message: String,
    by dueAt: TodoDate? = nil,
    warnBy warnAt: TodoDate? = nil
  ) {
    Self.check(message: message, dueAt: dueAt?.date, warnAt: warnAt?.date, conditionMet: nil)
  }

  private static func check(message: String, dueAt: Date?, warnAt: Date?, conditionMet: Bool?) {
    let config = configuration.withLock { $0 }
    let now = config.now()

    let byOmitted = dueAt == nil
    let ifOmitted = conditionMet == nil
    let warnByOmitted = warnAt == nil

    let isPastDueDate = dueAt.map { now > $0 } ?? true
    let dieConditionMet = conditionMet ?? true
    let noConditionsGiven = byOmitted && ifOmitted && warnByOmitted
    let onlyWarnConditionGiven = ifOmitted && byOmitted && !warnByOmitted

    let readyToDie = isPastDueDate && dieConditionMet && !onlyWarnConditionGiven
    let shouldDie = noConditionsGiven || readyToDie
    let shouldWarn = warnAt.map { now > $0 } ?? false

    let todo = Todo(message: message, dueAt: dueAt, warnAt: warnAt, conditionMet: conditionMet)
    if shouldDie {
      config.die(todo)
    } else if shouldWarn {
      config.warn(todo)
    }
  }

  static func dieMessage(for todo: Todo) -> String {
    [
      "TODO: \"\(todo.message)\"",
      todo.dueAt.map { " came due on \(dateString($0))" },
      todo.dueAt != nil && todo.conditionMet == true ? " and" : nil,
      todo.conditionMet == true ? " has met the conditions to be acted upon" : nil,
      ". Do it!"
    ].compactMap(\.self).joined()
  }

  static func warnMessage(for todo: Todo) -> String {
    [
      "TODO: \"\(todo.message)\"",
      todo.dueAt.map { " is due on \(dateString($0))" },
      todo.warnAt != nil && todo.conditionMet == true ? " and" : nil,
      todo.conditionMet == true ? " has met the conditions to be acted upon" : nil,
      ". Don't forget!"
    ].compactMap(\.self).joined()
  }

  private static func dateString(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }
}
