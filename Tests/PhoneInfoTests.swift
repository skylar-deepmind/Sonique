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
