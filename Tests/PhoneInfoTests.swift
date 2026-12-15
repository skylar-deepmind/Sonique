import Foundation
import Testing

@testable import SoniqueKit

@Test func batteryAndFirmwareCanArriveIndependently() {
  var info = PhoneInfo()
  #expect(info.label == nil)
  info.acceptFirmware(Data("2.0.3\0".utf8))
  #expect(info.label == "固件 2.0.3")
  info.acceptBattery(Data([87]))
  #expect(info.label == "电量 87%  ·  固件 2.0.3")
}

@Test func ignoreInvalidValuesAndUnstructuredIdentityText() {
  var info = PhoneInfo()
  for bytes in [Data(), Data([255]), Data([0, 1])] { info.acceptBattery(bytes) }
  for text in ["", "N/A", "2..3", "sample id", "2.0.3x"] { info.acceptFirmware(Data(text.utf8)) }
  #expect(info.label == nil)
  info.acceptBattery(Data([0]))
  #expect(info.battery == 0)
}

@Test func acceptsClipAdvertisementNamesOnly() {
  #expect(PhoneInfo.namedClip("LE_LinkBuds Clip"))
  #expect(PhoneInfo.namedClip("LinkBuds Clip"))
  #expect(!PhoneInfo.namedClip("LinkBuds Fit"))
  #expect(!PhoneInfo.namedClip(nil))
  #expect(!PhoneInfo.namedClip("Clip copy"))
}

@Test func clipBatteryDoesNotPresentUnverifiedZeroAsEmpty() {
  var info = PhoneInfo()
  info.acceptBattery(Data([0]))
  #expect(info.label == nil)
  info.acceptFirmware(Data("2.0.3".utf8))
  #expect(info.label == "固件 2.0.3")
}

@Test func conflictingBatteryInstancesAreNotCombinedOrOverwritten() {
  for values: [UInt8] in [[70, 40], [40, 70], [0, 75], [75, 0]] {
    var info = PhoneInfo()
    for value in values { info.acceptBattery(Data([value])) }
    #expect(info.label == nil)
  }
  var same = PhoneInfo()
  for _ in 0..<2 { same.acceptBattery(Data([100])) }
  #expect(same.label == "电量 100%")
}

@Test func earLevelsValidateShapeAndOverrideTheGenericField() {
  var info = PhoneInfo()
  info.acceptBattery(Data([0]))
  info.ears = EarLevels([0x23, 9, 0, 0, 99, 0, 10, 10])
  #expect(info.label == "左 0% · 右 99%")
  for payload: [UInt8] in [
    [], [0x25, 9, 0, 0, 99, 0, 10, 10], [0x23, 9, 101, 0, 99, 0, 10, 10],
    [0x23, 9, 0, 0, 99, 255, 10, 10], [0x23, 9, 0, 0, 99, 0, 10],
  ] {
    #expect(EarLevels(payload) == nil)
  }
}
