import Foundation
import Testing
@testable import mind

struct JSONTests {
    @Test func keepsOrderAndDigits() throws {
        let source = #"{"b":1.0,"a":[1,2.50,-3e2,true,null,"x"],"c":{"z":"q","y":{}},"b2":0}"#
        #expect(try JSON(parsing: source).text == source)
    }

    @Test func ignoresSpaceBetweenParts() throws {
        let value = try JSON(parsing: " { \"y\" : 300 ,\n \"x\" : 201.0 } ")
        #expect(value.text == #"{"y":300,"x":201.0}"#)
        #expect(value["x"]?.double == 201)
        #expect(value["x"]?.int == 201)
        #expect(value["y"]?.int == 300)
        #expect(value["missing"] == nil)
    }

    @Test func readsEscapes() throws {
        let value = try JSON(parsing: #""caf\u00e9 \ud83d\ude00 \n\t\\ \/ \"q\"""#)
        #expect(value.string == "café 😀 \n\t\\ / \"q\"")
    }

    @Test func aLoneHalfOfAPairBecomesTheReplacementCharacter() throws {
        #expect(try JSON(parsing: #""a\ud83dz""#).string == "a\u{FFFD}z")
    }

    @Test func writesEscapes() throws {
        let value = JSON.string("line\nbreak \"quoted\" back\\slash \u{01} é 😀")
        #expect(value.text == #""line\nbreak \"quoted\" back\\slash \u0001 é 😀""#)
        #expect(try JSON(parsing: value.text) == value)
    }

    @Test func roundTripsALongString() throws {
        let long = String(repeating: "QUJDRA+/", count: 20_000)
        let value: JSON = ["data": .string(long)]
        #expect(try JSON(parsing: value.data)["data"]?.string == long)
    }

    @Test(arguments: [#"{"a":}"#, "[1,]", "01", #""abc"#, #"{"a":1} x"#, "", "{'a':1}", "[1 2]", "nul", "1.", "-", "\"a\nb\""])
    func refusesWhatIsNotJSON(_ text: String) {
        #expect(throws: JSON.ParseError.self) { try JSON(parsing: text) }
    }

    @Test func writesNumbersPlainly() {
        #expect(JSON(2.0).text == "2")
        #expect(JSON(0.5).text == "0.5")
        #expect(JSON(-17).text == "-17")
        #expect(JSON(Double.nan) == .null)
        #expect(JSON(1e20).double == 1e20)
    }

    @Test func buildsFromLiterals() {
        let value: JSON = ["name": "tap", "input": ["x": 1, "ok": true, "none": nil], "list": [1, 2.5, "three"]]
        #expect(value.text == #"{"name":"tap","input":{"x":1,"ok":true,"none":null},"list":[1,2.5,"three"]}"#)
        #expect(value["input"]?.withoutNulls.text == #"{"x":1,"ok":true}"#)
    }

    @Test func setsMembersInPlace() {
        var value: JSON = ["a": 1, "b": 2]
        value.set("a", to: "one")
        value.set("c", to: 3)
        #expect(value.text == #"{"a":"one","b":2,"c":3}"#)
        #expect(JSON.record(("a", 1), ("b", nil), ("c", true)).text == #"{"a":1,"c":true}"#)
    }

    @Test func refusesTooMuchNesting() {
        let deep = String(repeating: "[", count: 500) + String(repeating: "]", count: 500)
        #expect(throws: JSON.ParseError.self) { try JSON(parsing: deep) }
    }
}

struct ServerEventTests {
    @Test func splitsEvents() {
        var parser = ServerEventParser()
        var events: [ServerEvent] = []
        let lines = ["event: ping", "data: {}", "", ": a comment", "data:first", "data: second", "", "retry: 5", "data: last"]
        for line in lines {
            if let event = parser.take(line) {
                events.append(event)
            }
        }
        if let event = parser.finish() {
            events.append(event)
        }
        #expect(events == [
            ServerEvent(name: "ping", data: "{}"),
            ServerEvent(name: "message", data: "first\nsecond"),
            ServerEvent(name: "message", data: "last"),
        ])
    }

    @Test func aBlankLineWithNoDataIsNoEvent() {
        var parser = ServerEventParser()
        #expect(parser.take("") == nil)
        #expect(parser.take("event: lonely") == nil)
        #expect(parser.take("") == nil)
        #expect(parser.finish() == nil)
    }
}
