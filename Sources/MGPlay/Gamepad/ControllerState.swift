//  ControllerState.swift
//  MGPlay
//
//  Controller state model shared by the virtual gamepad, physical
//  controllers and the feedback sender.
//

import Foundation

struct ControllerButton: OptionSet {
    let rawValue: UInt32

    static let cross      = ControllerButton(rawValue: 1 << 0)
    static let moon       = ControllerButton(rawValue: 1 << 1)  // Circle
    static let box        = ControllerButton(rawValue: 1 << 2)  // Square
    static let pyramid    = ControllerButton(rawValue: 1 << 3)  // Triangle
    static let dpadLeft   = ControllerButton(rawValue: 1 << 4)
    static let dpadRight  = ControllerButton(rawValue: 1 << 5)
    static let dpadUp     = ControllerButton(rawValue: 1 << 6)
    static let dpadDown   = ControllerButton(rawValue: 1 << 7)
    static let l1         = ControllerButton(rawValue: 1 << 8)
    static let r1         = ControllerButton(rawValue: 1 << 9)
    static let l3         = ControllerButton(rawValue: 1 << 10)
    static let r3         = ControllerButton(rawValue: 1 << 11)
    static let options    = ControllerButton(rawValue: 1 << 12)
    static let share      = ControllerButton(rawValue: 1 << 13)
    static let touchpad   = ControllerButton(rawValue: 1 << 14)
    static let ps         = ControllerButton(rawValue: 1 << 15)
}

struct ControllerAnalogButton: OptionSet {
    let rawValue: UInt32
    static let l2 = ControllerAnalogButton(rawValue: 1 << 16)
    static let r2 = ControllerAnalogButton(rawValue: 1 << 17)
}

struct ControllerState: Equatable {
    var buttons: UInt32 = 0
    var l2: UInt8 = 0
    var r2: UInt8 = 0
    var leftX: Int16 = 0
    var leftY: Int16 = 0
    var rightX: Int16 = 0
    var rightY: Int16 = 0

    // Touchpad: one active touch is enough for remote play
    var touchActive: Bool = false
    var touchId: UInt8 = 0
    var touchX: UInt16 = 0    // 0...1919
    var touchY: UInt16 = 0    // 0...941

    // Motion (unused by the virtual pad, filled by physical controllers)
    var gyroX: Float = 0, gyroY: Float = 0, gyroZ: Float = 0
    var accelX: Float = 0, accelY: Float = 0, accelZ: Float = 0
    var orientX: Float = 0, orientY: Float = 0, orientZ: Float = 0, orientW: Float = 1

    static let idle = ControllerState()

    func buttonPressed(_ b: ControllerButton) -> Bool {
        buttons & b.rawValue != 0
    }
}
