#!/usr/bin/env swift
// The mirrored external screen is absent from hs.screen.allScreens(). Use
// CoreGraphics' online list to detect and unmirror it even after hs.reload().
//
// The mirror source is the MacBook, unless the MacBook is itself mirroring
// another display (a BetterDisplay virtual screen): then the external display
// mirrors that one too, so everything shows on the virtual screen.
import CoreGraphics
import Foundation

func fail(_ message: String) -> Never {
    fputs("\(message)\n", stderr)
    exit(1)
}

let commands = ["status", "source", "mirror", "unmirror"]
guard CommandLine.arguments.count == 2, commands.contains(CommandLine.arguments[1]) else {
    fail("Usage: displayMirrorRecovery.swift status|source|mirror|unmirror")
}
let command = CommandLine.arguments[1]

var count: CGDisplayCount = 0
guard CGGetOnlineDisplayList(0, nil, &count) == .success else {
    fail("Could not list online displays")
}
var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
let result = displays.withUnsafeMutableBufferPointer { buffer in
    CGGetOnlineDisplayList(count, buffer.baseAddress, &count)
}
guard result == .success else { fail("Could not read online displays") }

let online = Array(displays.prefix(Int(count)))
let internalDisplays = online.filter { CGDisplayIsBuiltin($0) != 0 }
guard internalDisplays.count == 1 else { fail("Expected one built-in display") }
let builtIn = internalDisplays[0]

let builtInSource = CGDisplayMirrorsDisplay(builtIn)
let source = online.contains(builtInSource) ? builtInSource : builtIn
let externalDisplays = online.filter { $0 != builtIn && $0 != source }
guard externalDisplays.count == 1 else {
    fail(source == builtIn
        ? "Expected one external display, found \(externalDisplays.count)"
        : "Expected one external display besides the virtual one, found \(externalDisplays.count)")
}
let external = externalDisplays[0]
let mirrored = CGDisplayMirrorsDisplay(external) == source

switch command {
case "status":
    print(mirrored ? "mirrored" : "extended")
    exit(0)
case "source":
    print(source == builtIn ? "builtin" : "virtual")
    exit(0)
case "mirror":
    guard !mirrored else { print("mirrored"); exit(0) }
case "unmirror":
    guard mirrored else { fail("External display is not mirroring the MacBook") }
default:
    break
}

var config: CGDisplayConfigRef?
guard CGBeginDisplayConfiguration(&config) == .success, let config else {
    fail("Could not start display configuration")
}
let target = command == "mirror" ? source : kCGNullDirectDisplay
guard CGConfigureDisplayMirrorOfDisplay(config, external, target) == .success else {
    CGCancelDisplayConfiguration(config)
    fail(command == "mirror" ? "Could not start display mirroring" : "Could not stop external display mirroring")
}
guard CGCompleteDisplayConfiguration(config, .forSession) == .success else {
    fail("Could not commit display configuration")
}
print(command == "mirror" ? "mirrored" : "extended")
