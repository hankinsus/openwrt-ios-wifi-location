import Foundation

/// 和 CLAuthorizationStatus 对应，但核心库不引用 CoreLocation，单测可以直接构造。
public enum AuthorizationReading: Equatable {
    case notDetermined
    case restricted
    case denied
    case whenInUse
    case always
    case unknown(Int)
}

public struct AuthorizationCopy: Equatable {
    public var statusLabel: String
    public var accuracyLabel: String
    public var blocksRecording: Bool
    public var explanation: String

    public init(statusLabel: String, accuracyLabel: String, blocksRecording: Bool, explanation: String) {
        self.statusLabel = statusLabel
        self.accuracyLabel = accuracyLabel
        self.blocksRecording = blocksRecording
        self.explanation = explanation
    }
}

/// `precise == nil` 表示还没有可用的精确/大致授权。true 是精确，false 是大致。
public func authorizationCopy(status: AuthorizationReading, precise: Bool?) -> AuthorizationCopy {
    switch status {
    case .notDetermined:
        return AuthorizationCopy(
            statusLabel: "未决定",
            accuracyLabel: "还没有授权",
            blocksRecording: false,
            explanation: "还没有请求定位权限。点「开始记录」后，系统会询问是否允许在使用期间定位。"
        )
    case .restricted:
        return AuthorizationCopy(
            statusLabel: "受限制",
            accuracyLabel: "不可用",
            blocksRecording: true,
            explanation: "定位受限制（例如家长控制或描述文件）。本程序读不到位置，也不会改系统定位。请在系统设置里解除限制后再试。"
        )
    case .denied:
        return AuthorizationCopy(
            statusLabel: "已拒绝",
            accuracyLabel: "不可用",
            blocksRecording: true,
            explanation: "系统已拒绝定位。iOS 不会再次弹出询问。请到系统设置里把本程序改成使用期间：iOS 15 在「隐私 → 定位服务」，较新的系统在「隐私与安全性 → 定位服务」。本程序没有别的通道可以读取位置。"
        )
    case .whenInUse:
        return authorizedCopy(statusLabel: "使用期间允许", precise: precise, extra: nil)
    case .always:
        return authorizedCopy(
            statusLabel: "始终允许",
            precise: precise,
            extra: "本程序只申请了使用期间定位。如果这里显示始终允许，那是系统当前的授权，程序不会把它改成别的状态。"
        )
    case .unknown(let code):
        return AuthorizationCopy(
            statusLabel: "未知（\(code)）",
            accuracyLabel: "未知",
            blocksRecording: true,
            explanation: "系统返回了本程序不认识的授权状态。没有开始记录。"
        )
    }
}

private func authorizedCopy(statusLabel: String, precise: Bool?, extra: String?) -> AuthorizationCopy {
    let accuracy: String
    let explanation: String
    switch precise {
    case true:
        accuracy = "精确"
        explanation = "当前是精确位置。"
    case false:
        accuracy = "大致"
        explanation = "当前是大致位置。坐标会被系统打散，精度也会变大。可以点「请求精确位置」做一次临时请求，或在系统设置里打开精确位置。这一步仍然只读。"
    case nil:
        accuracy = "未知"
        explanation = "已经授权，但还没有读到精确或大致。"
    }
    let text = [explanation, extra].compactMap { $0 }.joined(separator: "")
    return AuthorizationCopy(
        statusLabel: statusLabel,
        accuracyLabel: accuracy,
        blocksRecording: false,
        explanation: text
    )
}
