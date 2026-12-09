import Foundation
import SwiftMathModel

/// A nonallocating lower-bound pass over the actual Encodable graph. It visits
/// every diagnostic/metadata string, including values added by future fields.
/// JSON escaping and floating-point formatting can make the real file larger;
/// the final JSON byte check remains mandatory. Data uses JSON's base64 size.
enum ReportEncodingBudget {
    static func validate<T:Encodable>(_ value:T, limit:Int) throws {
        guard limit >= 0 else { throw ContractError.limitExceeded("Negative report byte limit") }
        let budget=Budget(limit)
        try Sink(budget).value(value)
        try budget.check()
    }
    private final class Budget {
        var remaining:Int
        var exceeded=false
        init(_ limit:Int) { remaining=limit }
        func add(_ count:Int) {
            guard !exceeded else { return }
            guard count >= 0, count <= remaining else { exceeded=true;return }
            remaining -= count
        }
        func text(_ value:String) { add(2);add(value.utf8.count) }
        func check() throws { if exceeded { throw ContractError.limitExceeded("Current report aggregate minimum bytes") } }
    }
    private final class Sink:Encoder {
        let budget:Budget
        var codingPath:[any CodingKey] { [] }
        var userInfo:[CodingUserInfoKey:Any] { [:] }
        init(_ budget:Budget) { self.budget=budget }
        func value<T:Encodable>(_ value:T) throws {
            try budget.check()
            if let data=value as? Data {
                // Divide first, then checked additions; never allocate base64.
                let groups=data.count/3, tail=data.count%3 == 0 ? 0:4
                guard groups <= (Int.max-tail-2)/4 else { throw ContractError.limitExceeded("Report base64 size overflow") }
                budget.add(groups*4+tail+2)
            } else { try value.encode(to:self) }
            try budget.check()
        }
        func container<Key:CodingKey>(keyedBy type:Key.Type) -> KeyedEncodingContainer<Key> {
            budget.add(2); return .init(Keys<Key>(self))
        }
        func unkeyedContainer() -> any UnkeyedEncodingContainer { budget.add(2);return Items(self) }
        func singleValueContainer() -> any SingleValueEncodingContainer { Scalar(self) }
    }
    private struct Keys<Key:CodingKey>:KeyedEncodingContainerProtocol {
        let sink:Sink
        var codingPath:[any CodingKey] { [] }
        var first=true
        init(_ sink:Sink) { self.sink=sink }
        mutating func key(_ name:String) {
            if !first { sink.budget.add(1) };first=false
            sink.budget.text(name);sink.budget.add(1)
        }
        mutating func encodeNil(forKey k:Key) throws { key(k.stringValue);sink.budget.add(4);try sink.budget.check() }
        mutating func encode<T:Encodable>(_ value:T,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Bool,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:String,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Double,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Float,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Int,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Int8,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Int16,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Int32,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:Int64,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:UInt,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:UInt8,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:UInt16,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:UInt32,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func encode(_ value:UInt64,forKey k:Key) throws { key(k.stringValue);try sink.value(value) }
        mutating func nestedContainer<N:CodingKey>(keyedBy type:N.Type,forKey k:Key) -> KeyedEncodingContainer<N> {
            key(k.stringValue);return sink.container(keyedBy:type)
        }
        mutating func nestedUnkeyedContainer(forKey k:Key) -> any UnkeyedEncodingContainer { key(k.stringValue);return sink.unkeyedContainer() }
        mutating func superEncoder() -> any Encoder { key("super");return sink }
        mutating func superEncoder(forKey k:Key) -> any Encoder { key(k.stringValue);return sink }
    }
    private struct Items:UnkeyedEncodingContainer {
        let sink:Sink
        var codingPath:[any CodingKey] { [] }
        var count=0
        init(_ sink:Sink) { self.sink=sink }
        mutating func item() { if count>0 { sink.budget.add(1) };count += 1 }
        mutating func encodeNil() throws { item();sink.budget.add(4);try sink.budget.check() }
        mutating func encode<T:Encodable>(_ value:T) throws { item();try sink.value(value) }
        mutating func encode(_ value:Bool) throws { item();try sink.value(value) }
        mutating func encode(_ value:String) throws { item();try sink.value(value) }
        mutating func encode(_ value:Double) throws { item();try sink.value(value) }
        mutating func encode(_ value:Float) throws { item();try sink.value(value) }
        mutating func encode(_ value:Int) throws { item();try sink.value(value) }
        mutating func encode(_ value:Int8) throws { item();try sink.value(value) }
        mutating func encode(_ value:Int16) throws { item();try sink.value(value) }
        mutating func encode(_ value:Int32) throws { item();try sink.value(value) }
        mutating func encode(_ value:Int64) throws { item();try sink.value(value) }
        mutating func encode(_ value:UInt) throws { item();try sink.value(value) }
        mutating func encode(_ value:UInt8) throws { item();try sink.value(value) }
        mutating func encode(_ value:UInt16) throws { item();try sink.value(value) }
        mutating func encode(_ value:UInt32) throws { item();try sink.value(value) }
        mutating func encode(_ value:UInt64) throws { item();try sink.value(value) }
        mutating func nestedContainer<N:CodingKey>(keyedBy type:N.Type) -> KeyedEncodingContainer<N> { item();return sink.container(keyedBy:type) }
        mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer { item();return sink.unkeyedContainer() }
        mutating func superEncoder() -> any Encoder { item();return sink }
    }
    private struct Scalar:SingleValueEncodingContainer {
        let sink:Sink
        var codingPath:[any CodingKey] { [] }
        init(_ sink:Sink) { self.sink=sink }
        mutating func finish(_ count:Int) throws { sink.budget.add(count);try sink.budget.check() }
        mutating func encodeNil() throws { try finish(4) }
        mutating func encode(_ value:Bool) throws { try finish(value ? 4:5) }
        mutating func encode(_ value:String) throws { sink.budget.text(value);try sink.budget.check() }
        mutating func encode(_ value:Double) throws {
            guard value.isFinite else { throw ContractError.invalid("Nonfinite report number") };try finish(1)
        }
        mutating func encode(_ value:Float) throws { try encode(Double(value)) }
        mutating func encode(_ value:Int) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:Int8) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:Int16) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:Int32) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:Int64) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:UInt) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:UInt8) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:UInt16) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:UInt32) throws { try finish(String(value).utf8.count) }
        mutating func encode(_ value:UInt64) throws { try finish(String(value).utf8.count) }
        mutating func encode<T:Encodable>(_ value:T) throws { try sink.value(value) }
    }
}
