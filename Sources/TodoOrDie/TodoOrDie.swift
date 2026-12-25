import Foundation
import Synchronization
import os

/// Parses a date written as `"yyyy-MM-dd"` (interpreted as local midnight) or
/// a full ISO 8601 timestamp, because Swift has no terse way to write one.
///
///     TodoOrDie("Update after APIv2 goes live", by: TodoDate("2026-08-01"))
///
/// An unparseable string is a programmer error and halts debug builds. Release
/// builds log a fault and return `Date.distantPast`, so the TODO is overdue.
public func TodoDate(_ string: String) -> Date {
  let dayFormatter = DateFormatter()
  dayFormatter.locale = Locale(identifier: "en_US_POSIX")
  dayFormatter.timeZone = .gmt
  dayFormatter.dateFormat = "yyyy-MM-dd"
  if let day = dayFormatter.date(from: string) {
    // Some zones skip midnight when daylight saving begins. DateFormatter
    // rejects those days, but Calendar gives the first moment that exists.
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let components = calendar.dateComponents([.year, .month, .day], from: day)
    calendar.timeZone = .current
    if let midnight = calendar.date(from: components) {
      return midnight
    }
  }
  let iso = ISO8601DateFormatter()
  if let date = iso.date(from: string) {
    return date
  }
  iso.formatOptions.insert(.withFractionalSeconds)
  if let date = iso.date(from: string) {
    return date
  }
  let message = "TodoOrDie couldn't parse the date \"\(string)\" (expected \"yyyy-MM-dd\" or an ISO 8601 timestamp)"
  #if DEBUG
    fatalError(message)
  #else
    TodoOrDie.logger.fault("\(message, privacy: .public)")
    return .distantPast
  #endif
}

/// A Swift port of the `todo_or_die` Ruby gem.
///
/// Mark a TODO anywhere in your code:
///
///     TodoOrDie("delete this after the JS app has propagated", by: TodoDate("2026-08-01"))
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

    /// The canonical message the default `die` handler crashes or logs with.
    public var dieMessage: String {
      [
        "TODO: \"\(message)\"",
        dueAt.map { " came due on \(Self.dateString($0))" },
        dueAt != nil && conditionMet == true ? " and" : nil,
        conditionMet == true ? " has met the conditions to be acted upon" : nil,
        ". Do it!"
      ].compactMap(\.self).joined()
    }

    /// The canonical message the default `warn` handler prints and logs.
    public var warnMessage: String {
      [
        "TODO: \"\(message)\"",
        dueAt.map { " is due on \(Self.dateString($0))" },
        warnAt != nil && conditionMet == true ? " and" : nil,
        conditionMet == true ? " has met the conditions to be acted upon" : nil,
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

  public typealias Handler = @Sendable (Todo) -> Void
  public typealias Clock = @Sendable () -> Date

  struct Configuration: Sendable {
    var die: Handler
    var warn: Handler
    var now: Clock

    static let `default` = Configuration(
      die: { todo in
        #if DEBUG
          fatalError(todo.dieMessage)
        #else
          logger.fault("\(todo.dieMessage, privacy: .public)")
        #endif
      },
      warn: { todo in
        print(todo.warnMessage)
        logger.warning("\(todo.warnMessage, privacy: .public)")
      },
      now: { Date() }
    )
  }

  fileprivate static let logger = Logger(subsystem: "todo_or_die", category: "TODO")
  private static let configuration = Mutex<Configuration>(.default)

  /// Replaces any of the current `die`, `warn`, or `now` hooks. Omitted
  /// parameters are left as-is (mirroring the Ruby gem's merging `config`).
  public static func configure(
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
    by dueAt: Date? = nil,
    warnBy warnAt: Date? = nil,
    if condition: @autoclosure () -> Bool
  ) {
    Self.check(message: message, dueAt: dueAt, warnAt: warnAt, conditionMet: condition())
  }

  @discardableResult
  public init(
    _ message: String,
    by dueAt: Date? = nil,
    warnBy warnAt: Date? = nil
  ) {
    Self.check(message: message, dueAt: dueAt, warnAt: warnAt, conditionMet: nil)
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
}
