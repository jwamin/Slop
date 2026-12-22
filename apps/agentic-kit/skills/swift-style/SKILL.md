---
description: Swift code style and API naming rules for agentic-kit projects. Use when writing, editing or reviewing Swift code (Package.swift, .swift files, Xcode projects).
---
# Swift style

Guidance distilled from the sources at the end, not a copy of any of them. Precedence: the project's `AGENTS.md` > the project's own `.swift-format` / SwiftLint config > this file. Where the guides disagree, the kit follows swift-format defaults. Style never outweighs correctness or the task's scope: do not reformat unrelated code.

## 1. Naming and API design
Based on the Swift API Design Guidelines.
- Clarity at the point of use beats brevity. Include the words needed to avoid ambiguity, drop words that repeat what the type already says, and name things by role, not by type.
- Make call sites read as fluent phrases: `x.insert(y, at: z)`.
- Factory methods start with `make`.
- Mutating and nonmutating pairs share a stem: `sort()` / `sorted()`, `formUnion` / `union`.
- Boolean members read as assertions: `isEmpty`.
- Protocols that say what something is are nouns; capabilities use -able, -ible or -ing.
- Types and protocols are UpperCamelCase; everything else is lowerCamelCase. Acronyms keep one case throughout the word: `userSMTPServer`, `utf8Bytes`.
- Avoid abbreviations.
- Argument labels:
  - Omit the label when the arguments cannot be told apart.
  - Put a label after a preposition.
  - Omit the first label when it forms a grammatical phrase with the base name.
  - Always label defaulted arguments, and place them last.
- Prefer methods and properties to free functions.
- Prefer one method with defaulted parameters to a family of overloads.
- Use `#fileID` in production APIs, `#filePath` in test helpers and scripts, and `#file` only for Swift 5.2 and earlier.
- Document every public and open declaration (see section 5). The API Design Guidelines recommend a doc comment for every declaration, and the Google guide requires one for public and open; the kit requires public and open and encourages the rest.

## 2. Formatting defaults
These are swift-format defaults (swift-format is Apache 2.0).
- 100-column lines, 2-space indentation, spaces not tabs, at most one blank line in a row.
- K&R braces; no semicolons; one statement per line; no parentheses around conditions.
- One variable per declaration; no horizontal alignment.
- `//` comments, not `/* */`.
- Trailing commas in multi-line collection literals.
- One `case` per line in enums.
- Imports sorted and grouped.

Convention from the Google and Kodeco guides, not a swift-format default: organise code with `// MARK:` sections.

Run it, always under a `timeout`:
- `timeout 120 swift format lint --strict -r Sources Tests`
- Swift 6 toolchains include `swift format`; older setups use the separate `swift-format` binary.
- Configuration is a JSON `.swift-format` file, found by walking up from each file. `swift format dump-configuration` prints the defaults.
- Run `swift format format -i` only when the task says to reformat.

## 3. Language practices
Mostly conventions from the Google, Kodeco and Airbnb guides, not compiler rules. Follow the project's existing choice when it differs.
- Use access control, not underscore prefixes, to hide things.
- Omit redundant access levels; put no access modifier on an extension declaration.
- Prefer `private` to `fileprivate`.
- `let` by default; `var` only when mutated.
- Omit `self` unless required.
- `guard` for early exits; `for ... where` when the loop body is only an `if`.
- Shorthand types: `[T]`, `[K: V]`, `T?`.
- Test with `value != nil`, not `if let _ = value`. Use the `if let x` shorthand when unwrapping.
- No force-unwrap, force-cast or `try!` outside tests. Where a force-unwrap or force-cast is truly needed, add a comment stating the invariant; `try!` is not allowed outside tests.
- Implicitly unwrapped optionals only for UI outlets and test fixtures.
- Return an Optional or throw instead of using sentinel values.
- Put protocol conformances in their own extensions, introduced by `// MARK: -`.
- Mark classes `final` where subclassing is not intended.
- Closures: trailing syntax only when there is a single trailing closure; label multiple closures. Capture `[weak self]` and then `guard let self`.
- Avoid custom operators.
- Keep trapping arithmetic by default; do not switch to wrapping operators without a reason.
- Global constants are lowerCamelCase, with no `k` or `g` prefix.
- Fix easy compiler warnings.
- Name event handlers in the past tense: `didTapSave`.

## 4. File organisation
- One primary type per file, named after the type.
- Conformance extensions go in `Type+Protocol.swift`.
- Keep related overloads together.
- Remove unused code and leftover template placeholder comments.

## 5. Documentation comments
- Use `///` only.
- Start with a summary fragment, then `- Parameter(s):`, `- Returns:` and `- Throws:` where they apply.
- Document every public and open declaration; a comment on other declarations is encouraged.

## 6. For the roles
- implementer: follow this file, and run the project's lint command if `AGENTS.md` names one.
- reviewer: report violations as minor findings. A force-unwrap, force-cast or `try!` without justification outside tests may be major.
- designer: apply it to SwiftUI and UIKit code too.

## 7. Sources
Last reviewed: 2026-12-18. Licence notes record only what was seen on the pages or repositories.
- Swift API Design Guidelines, https://www.swift.org/documentation/api-design-guidelines/ (page shows "Copyright © 2026 Apple Inc. All rights reserved." and links a licence page that was not read, so this file paraphrases).
- Google Swift Style Guide, https://google.github.io/swift/ (page shows no licence notice; paraphrased).
- swift-format, https://github.com/swiftlang/swift-format (Apache 2.0, LICENSE.txt, with the Runtime Library Exception).
- Kodeco Swift Style Guide, https://github.com/kodecocodes/swift-style-guide (MIT, LICENSE.txt, Copyright 2024 Kodeco Inc.; written for Swift 5, maintenance unclear).
- Airbnb Swift Style Guide, https://github.com/airbnb/swift (MIT, per the repository page).
