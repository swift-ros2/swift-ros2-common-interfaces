// MessageDescriptionTests.swift
// The field descriptions, values, definitions and type lists that swift-ros2-gen writes.

import CommonInterfaces
import Foundation
import SwiftROS2CDR
import SwiftROS2Messages
import XCTest

final class MessageDescriptionTests: XCTestCase {
    /// Every package's type list, as a consumer that looks types up by name gathers them.
    private static let allTypes: [any (ROS2Message & ROS2DescribedMessage).Type] =
        DiagnosticMsgsMessageTypes.all + GeometryMsgsMessageTypes.all + NavMsgsMessageTypes.all
        + SensorMsgsMessageTypes.all + ShapeMsgsMessageTypes.all + StdMsgsMessageTypes.all
        + StereoMsgsMessageTypes.all + Tf2MsgsMessageTypes.all + TrajectoryMsgsMessageTypes.all
        + VisualizationMsgsMessageTypes.all

    func testTypeListsHoldEveryMessageOnce() {
        let names = Self.allTypes.map { $0.rosTypeName }
        XCTAssertEqual(names.count, 124)
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertTrue(names.allSatisfy { $0.contains("/msg/") })
        let sensorNames = SensorMsgsMessageTypes.all.map { $0.rosTypeName }
        XCTAssertEqual(sensorNames, sensorNames.sorted())
        for type in Self.allTypes {
            XCTAssertEqual(type.rosTypeName, type.typeInfo.typeName)
        }
    }

    /// Every field of every type reads a value of its described kind, from a message decoded
    /// out of zeros (numbers 0, empty strings and sequences, arrays of their length).
    func testEveryFieldReadsAValueOfItsType() throws {
        for type in Self.allTypes {
            let decoder = try CDRDecoder(data: Data([0, 1, 0, 0]) + Data(count: 1 << 16))
            let message = try type.init(from: decoder)
            for (index, field) in type.fields.enumerated() {
                let value = try XCTUnwrap(message.value(ofFieldAt: index), "\(type.rosTypeName).\(field.name)")
                XCTAssertTrue(Self.matches(value, field.type), "\(type.rosTypeName).\(field.name): \(value)")
            }
            XCTAssertNil(message.value(ofFieldAt: type.fields.count))
        }
    }

    func testLaserScanFieldsByROSName() {
        var scan = LaserScan()
        scan.angleMin = -1.5
        scan.ranges = [1, 2.5]
        XCTAssertEqual(LaserScan.fields.map(\.name).prefix(3), ["header", "angle_min", "angle_max"])
        XCTAssertEqual(scan.value(ofField: "angle_min")?.number, -1.5)
        XCTAssertNil(scan.value(ofField: "angleMin"))
        guard case .array(let ranges) = scan.value(ofField: "ranges") else { return XCTFail("ranges") }
        XCTAssertEqual(ranges.map(\.number), [1, 2.5])
    }

    func testNestedFieldsAreReadThroughTheirMessages() {
        let odometry = Odometry(
            header: Header(sec: 5, nanosec: 6, frameId: "odom"),
            twist: TwistWithCovariance(twist: Twist(linear: Vector3(x: 0.75))))
        guard case .message(let twist) = odometry.value(ofField: "twist"),
            case .message(let inner) = twist.value(ofField: "twist"),
            case .message(let linear) = inner.value(ofField: "linear")
        else { return XCTFail("twist.twist.linear") }
        XCTAssertEqual(linear.value(ofField: "x")?.number, 0.75)
        guard case .message(let header) = odometry.value(ofField: "header"),
            case .message(let stamp) = header.value(ofField: "stamp")
        else { return XCTFail("header.stamp") }
        XCTAssertEqual(stamp.value(ofField: "sec")?.number, 5)
    }

    func testImuDefinitionListsItsDependenciesOnce() {
        let separator = String(repeating: "=", count: 80)
        XCTAssertEqual(
            Imu.messageDefinition(for: .jazzy),
            """
            std_msgs/Header header
            geometry_msgs/Quaternion orientation
            float64[9] orientation_covariance
            geometry_msgs/Vector3 angular_velocity
            float64[9] angular_velocity_covariance
            geometry_msgs/Vector3 linear_acceleration
            float64[9] linear_acceleration_covariance
            \(separator)
            MSG: std_msgs/Header
            builtin_interfaces/Time stamp
            string frame_id
            \(separator)
            MSG: builtin_interfaces/Time
            int32 sec
            uint32 nanosec
            \(separator)
            MSG: geometry_msgs/Quaternion
            float64 x 0.0
            float64 y 0.0
            float64 z 0.0
            float64 w 1.0
            \(separator)
            MSG: geometry_msgs/Vector3
            float64 x
            float64 y
            float64 z

            """)
    }

    func testBatteryStateDefinitionStartsWithItsConstants() {
        let text = BatteryState.messageDefinition(for: .lyrical)
        XCTAssertTrue(text.hasPrefix("uint8 POWER_SUPPLY_STATUS_UNKNOWN=0\n"))
        XCTAssertTrue(text.contains("\nstd_msgs/Header header\nfloat32 voltage\n"))
        XCTAssertEqual(BatteryState.constants.count, 23)
    }

    /// Whether `value` is of the kind `type` describes.
    private static func matches(_ value: ROS2FieldValue, _ fieldType: ROS2FieldType) -> Bool {
        switch (value, fieldType) {
        case (.bool, .bool): return true
        case (.int, .char), (.int, .int8), (.int, .int16), (.int, .int32), (.int, .int64): return true
        case (.uint, .byte), (.uint, .uint8), (.uint, .uint16), (.uint, .uint32), (.uint, .uint64): return true
        case (.float, .float32), (.float, .float64): return true
        case (.string, .string), (.string, .wstring): return true
        case (.message(let message), .message(let described)):
            return type(of: message).rosTypeName == described.rosTypeName
        case (.array(let elements), .array(let element, let length)):
            return elements.count == length && elements.allSatisfy { matches($0, element) }
        case (.array(let elements), .sequence(let element, _)):
            return elements.allSatisfy { matches($0, element) }
        default: return false
        }
    }
}
