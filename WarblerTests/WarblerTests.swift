import XCTest
@testable import Warbler

final class WarblerTests: XCTestCase {
    func testExample() throws {
        // XCTest Documentation
        // https://developer.apple.com/documentation/xctest

        // Defining Test Cases and Test Methods
        // https://developer.apple.com/documentation/xctest/defining_test_cases_and_test_methods
    }
    
    func testJSONFormatter() throws {
        let dic: [String: Any] = [
            "a": 123,
            "b": "456",
            "c": true,
            "d": ["1", "2", "3"],
            "e": [
                "q": "你好"
            ]
        ]
        
        XCTAssertTrue(JSONSerialization.isValidJSONObject(dic))
        let data1 = try JSONSerialization.data(withJSONObject: dic, options: .fragmentsAllowed)
        print(String(data: data1, encoding: .utf8)!)
        
        let data2 = try JSONSerialization.data(withJSONObject: dic, options: .withoutEscapingSlashes)
        print(String(data: data2, encoding: .utf8)!)
    }
}
