import Testing
@testable import SiliconMonitor

@Suite struct ThermalBoostTests {
    @Test func startsOnlyAfterThreeHotReadings() {
        var b = ThermalBoost()
        b.update(temperature: 99, hotReadings: 2, now: 0)
        #expect(!b.active)
        b.update(temperature: 99, hotReadings: 3, now: 2)
        #expect(b.active)
    }

    @Test func endsAfterStayingCool() {
        var b = ThermalBoost()
        b.update(temperature: 99, hotReadings: 3, now: 0)
        b.update(temperature: 80, hotReadings: 0, now: 10)
        b.update(temperature: 80, hotReadings: 0, now: 39)
        #expect(b.active)
        b.update(temperature: 80, hotReadings: 0, now: 40)
        #expect(!b.active)
    }

    @Test func warmingAgainRestartsTheWait() {
        var b = ThermalBoost()
        b.update(temperature: 99, hotReadings: 3, now: 0)
        b.update(temperature: 80, hotReadings: 0, now: 10)
        b.update(temperature: 90, hotReadings: 0, now: 20)
        b.update(temperature: 80, hotReadings: 0, now: 45)
        #expect(b.active)
    }
}
