import SwiftUI

/// Six boxes filled by one invisible text field. Sends the code by itself when the last box is filled.
struct CodeEntry: View {
    let wasWrong: Bool
    let onSubmit: (String) -> Void
    private static let length = 6
    @State private var code = ""
    @State private var isLongCode = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            if isLongCode { longField } else { boxes }
            if wasWrong, code.isEmpty {
                Label("Mã không đúng hoặc đã được đổi.", systemImage: "exclamationmark.circle.fill").font(.subheadline).foregroundStyle(.red)
            }
            if isLongCode {
                Button("Kết nối", action: submit).buttonStyle(.primary).disabled(trimmed.isEmpty)
            }
            Button(isLongCode ? "Dùng mã 6 ký tự" : "Mã của tôi dài hơn") {
                code = ""
                isLongCode.toggle()
                isFocused = true
            }
            .font(.subheadline).frame(minHeight: 44)
        }
        .onAppear { isFocused = true }
        .sensoryFeedback(.error, trigger: wasWrong, condition: { _, isWrong in isWrong })
    }

    private var trimmed: String { code.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var longField: some View {
        TextField("Mã truy cập", text: $code)
            .focused($isFocused).textInputAutocapitalization(.never).autocorrectionDisabled()
            .font(.title3.monospaced()).multilineTextAlignment(.center).submitLabel(.go).onSubmit(submit)
            .frame(minHeight: 54).background(.quaternary, in: .rect(cornerRadius: 14))
    }

    private var boxes: some View {
        HStack(spacing: 8) {
            ForEach(0..<Self.length, id: \.self) { index in
                let character = index < code.count ? String(code[code.index(code.startIndex, offsetBy: index)]) : ""
                Text(verbatim: character)
                    .font(.system(size: 26, weight: .semibold, design: .monospaced))
                    .frame(maxWidth: 48).frame(height: 58)
                    .background(.quaternary, in: .rect(cornerRadius: 13))
                    .overlay {
                        RoundedRectangle(cornerRadius: 13)
                            .strokeBorder(index == code.count && isFocused ? Color.brand : wasWrong && code.isEmpty ? .red.opacity(0.7) : .clear, lineWidth: 2)
                    }
            }
        }
        .accessibilityHidden(true)
        .overlay {
            TextField(text: $code) { EmptyView() }
                .accessibilityLabel("Mã truy cập")
                .focused($isFocused).textInputAutocapitalization(.characters).autocorrectionDisabled()
                .keyboardType(.asciiCapable).textContentType(.oneTimeCode)
                .foregroundStyle(.clear).tint(.clear).frame(maxHeight: .infinity)
        }
        .onChange(of: code) { _, text in
            guard !isLongCode else { return }
            let clean = String(text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(Self.length))
            if clean != text { code = clean } else if clean.count == Self.length { submit() }
        }
    }

    private func submit() {
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
        code = ""
    }
}
