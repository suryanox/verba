# Verba

Native macOS voice-to-text and writing assistant.

## Requirements

- A Mac with Apple silicon (M1 or later)
- macOS 15 or later to build and run
- Xcode 16 or later (Swift 6)
- macOS 26 with Apple Intelligence turned on, for the AI features: fix, polish, shorten, tone, Ask AI, Explain, and Discuss. Dictation and editing work without it.
- Microphone and Speech Recognition permission, which the app asks for on first launch
- An internet connection for Explain (it downloads the page you give it) and for Discuss's web research. The AI itself runs on your Mac. Discuss sends only short topic keywords to Wikipedia and DuckDuckGo, never your draft, and you can turn that off with the **Web** button.
- Optional: [SwiftLint](https://github.com/realm/SwiftLint) (`brew install swiftlint`) for `make check`

## How to run

```bash
make app
open .build/Verba.app
```

Other commands:

```bash
make test    # run the tests
make check   # lint, test, and build
make icon    # regenerate the app icon
```

## Screenshots

<p align="center">
  <img src="screenshots/screenshot-1.png" alt="Verba screenshot 1" width="820">
</p>

<p align="center">
  <img src="screenshots/screenshot-2.png" alt="Verba screenshot 2" width="405">
  <img src="screenshots/screenshot-3.png" alt="Verba screenshot 3" width="405">
</p>

## Features

- **Speak or type:** dictate with the microphone button or `⌥Space`, or just start typing. Dictation is added to what you already wrote.
- **Writing tools:** fix grammar, polish, shorten, or change tone (`⌘1`, `⌘2`, `⌘3`) using on-device Apple Intelligence.
- **Undo, redo, and history:** `⌘Z` works across typing, dictation, and AI edits, and the History popover keeps restorable snapshots between launches.
- **Personal look:** four themes (Midnight, Graphite, Paper, Sepia), four typefaces, adjustable size, line spacing, and column width.
- **Focus mode:** the toolbar fades while you type and returns when you move the mouse.
- **Four modes:** a switcher at the bottom picks **Write**, **Ask AI**, **Explain**, or **Discuss**, and the controls below it change to match.
- **Ask AI:** dictate a prompt and the on-device AI's answer is added to your document.
- **Explain:** paste an article link and get a plain-language lesson in a fixed shape (what it's about, how they did it, what they found), plus a whiteboard you can take in at a glance: what it is, the steps with pictures and captions, and the result. Copy it as an image.
- **Discuss:** talk to Verba by voice and read its replies as text. It decides whether to look something up, checks Wikipedia and DuckDuckGo when it helps, then answers concisely, following the 7 C's of communication. Every follow-up carries the conversation history. Replies say when no web sources were found, a question that fails stays in the thread with a retry, and the **Web** button keeps everything offline.
- **Drafts autosave** and can be exported as plain text with `⌘S`.

## Architectural direction

Verba is intentionally macOS-only and Swift-only. SwiftUI will own the visual components, while AppKit will handle the menu bar app, floating panels, global events, accessibility, and text insertion.

The first implementation should use explicit protocols around transcription, writing intelligence, and text insertion. This lets us test the state machine without requiring a microphone, Accessibility permission, or an Apple Intelligence-capable Mac.

## Patterns in use

- **State machine:** `VerbaSession` owns the legal lifecycle transitions.
- **Ports and adapters:** `Transcriber`, `TextInserter`, `WritingAssistant`, and `ActivationController` isolate system services from feature logic.
- **Coordinator/composition root:** `AppCoordinator` constructs and connects application services; UI and delegates do not create infrastructure directly.
- **MVVM where needed:** overlay screens will keep presentation state in view models instead of embedding behavior in SwiftUI views.
