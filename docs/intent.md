# Sonique

## Users and outcomes

A listener who already uses Sony | Sound Connect wants to reliably find their headphones and spend less time changing sound on a Mac or iPhone. The user reports intermittent recognition failures. The cause and failure rate are unknown.

## Scope and acceptance

Start with a runnable project on both platforms. Show what the OS can see, let the listener recover from stale results and distinguish detection from the ability to adjust sound. Require device readback before confirming a setting. See [T-004](progress.md) for Mac controls and the remaining iPhone work. Keep other inconveniences open until a concrete use case appears. Other operating systems are outside the initial scope. Sonique is now a public GPL-3.0-only project.

See [decisions](decisions.md) for open choices and [progress](progress.md) for verification.

## Initial model and design · 2026-12-13

Focus on LinkBuds Clip (WF-LC900). Present 标准, 背景音, 人声增强 and 漏音抑制 in that order. The light purple grid is provisional. Review it as real device control becomes available. [Startup acceptance](project-prompt.md) separates an operating system observation and local UI preview from the eventual hardware behavior.
