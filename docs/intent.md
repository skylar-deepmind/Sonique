# Sonique

## Users and outcomes

A listener wants to switch modes from an iPhone or Mac when Bluetooth audio already works but Sony | Sound Connect sometimes fails to recognize the Clip. The reported problem is app recognition, not audio dropouts. With only the right earbud in use, the listener cannot use the left earbud's default mode gesture. The goal is to switch without taking out the left earbud, opening Sound Connect or reconnecting Bluetooth. The cause and failure rate remain unknown.

## Scope and acceptance

Start with a runnable project on both platforms. Show what the OS can see, let the listener recover from stale results and distinguish detection from the ability to adjust sound. Require device readback before confirming a setting. See [T-004](progress.md) for Mac controls and the remaining iPhone work. Keep other inconveniences open until a concrete use case appears. Other operating systems are outside the initial scope. Sonique is now a public GPL-3.0-only project.

See [decisions](decisions.md) for open choices and [progress](progress.md) for verification.

## Initial model and design · 2026-12-13

Focus on LinkBuds Clip (WF-LC900). Present 标准, 背景音, 人声增强 and 漏音抑制 in that order. The light purple grid is provisional. Review it as real device control becomes available. [Startup acceptance](project-prompt.md) separates an operating system observation and local UI preview from the eventual hardware behavior.
