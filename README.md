# TODO or Die! (for Swift)

A Swift port of the [todo_or_die](https://github.com/searls/todo_or_die) Ruby
gem, for iOS, macOS, watchOS, tvOS, and visionOS 26+.

## Usage

Add the package to your project:

```swift
.package(url: "https://github.com/searls/swift-todo_or_die", from: "0.1.0")
```

Once imported, you can mark TODOs for yourself anywhere you like:

```swift
import TodoOrDie

TodoOrDie("Update after APIv2 goes live", by: TodoDate("2026-08-01"))
```

### The awful way you used to procrastinate

In the Bad Old Days™, if you had a bit of code you knew you needed to change
later, you might leave yourself a code comment to remind yourself to change it:

```swift
final class UsersViewController: UIViewController {
  // TODO: remember to delete after the new JS app has propagated
  override func viewDidLoad() {
    super.viewDidLoad()
    redirectToRoot()
  }
}
```

The comment does nothing to remind you or anyone else to actually delete the
code. This library replaces that comment with a time bomb:

```swift
final class UsersViewController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    TodoOrDie("delete after the new JS app has propagated", by: TodoDate("2026-08-01"))
    redirectToRoot()
  }
}
```

Nothing will happen at all until August 1st, at which point the library will
halt debug builds whenever this code runs until someone deals with it.

You may also pass a condition, which is evaluated lazily thanks to
`@autoclosure`:

```swift
TodoOrDie("delete after someone wins", if: User.count > 1_000_000)
```

You can pass both `by:` and `if:` (both must be met to die), a `warnBy:` date
that logs a reminder without dying, or, I guess, nothing at all (which dies
as soon as `TodoOrDie` is invoked).

`by:` and `warnBy:` take plain `Date` values. Because Swift has no terse way
to write a date, the `TodoDate` function parses `"yyyy-MM-dd"` (as local
midnight) or a full ISO 8601 timestamp into a `Date`. Feeding it an
unparseable string is a programmer error and halts debug builds. Release builds
log a fault and treat the TODO as overdue, so a typo can't silently disarm it.

### What kind of death?

The Ruby gem raises in development and logs in production (when Rails is
around). The Swift analog:

- **Debug builds** (`DEBUG` defined): the default `die` hook calls
  `fatalError` with a message like:

  ```
  TODO: "Visit Wisconsin" came due on 2026-11-09. Do it!
  ```

- **Release builds**: it logs a fault via `os.Logger` (subsystem
  `todo_or_die`) instead, so your users' weekends are spared even if yours
  isn't.

Xcode builds packages for debugging when a configuration's name contains
"Debug" or "Development", so avoid those words in the name of any configuration
you ship.

The default `warn` hook prints and logs a warning like:

```
TODO: "Fix stuff" is due on 2026-08-01. Don't forget!
```

### Wait, won't sprinkling time bombs throughout my app ruin my weekend?

Sure will! It's "TODO or Die", not "TODO and Remember to Pace Yourself".

To appease your boss, you may customize the hooks. Each hook receives a
`TodoOrDie.Todo` carrying the `message`, `dueAt`, `warnAt`, and
`conditionMet` values, plus the canonical `dieMessage`/`warnMessage` strings
in case you just want to reroute them:

```swift
TodoOrDie.configure(
  die: { todo in
    if todo.message.contains("Karen") {
      fatalError("Hey Karen your code's broke")
    }
  }
)
```

Now, any `TodoOrDie(...)` invocations in your codebase (other than Karen's)
will be ignored. You can restore the default hooks with `TodoOrDie.reset()`,
and you can stub the clock in tests with
`TodoOrDie.configure(now: { someDate })`.

## Pro-tip

Cute date helpers are awesome, but don't think you're going to be able to do
this and actually accomplish anything:

```swift
TodoOrDie("Update after APIv2 goes live", by: .now.addingTimeInterval(14 * 86_400))
```

It will never be two weeks from now.
