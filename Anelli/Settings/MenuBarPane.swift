import AnelliCore
import SwiftUI

struct MenuBarPane: View {
    @Bindable var settings: AppSettings
    let store: AccountStore

    private static let percentageFooter = "Closest Limit follows the most-used limit: usually the 5-hour session on Pro and Max, "
        + "and the week on Ultra. Two Bars always shows both."

    var body: some View {
        Form {
            icon
            percentage
            appearance
        }
        .formStyle(.grouped)
    }

    private var icon: some View {
        Section {
            HStack(spacing: 10) {
                ForEach(IconStyle.allCases, id: \.self) { style in
                    IconTile(style: style, isSelected: settings.iconStyle == style) {
                        settings.iconStyle = style
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Icon")
        }
    }

    private var percentage: some View {
        Section {
            Picker("Show percentage", selection: $settings.percentVisibility) {
                ForEach(PercentVisibility.allCases, id: \.self) { visibility in
                    Text(visibility.title).tag(visibility)
                }
            }
            .pickerStyle(.segmented)
            Picker(selection: $settings.percentMode) {
                ForEach(PercentMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            } label: {
                Text("Show")
                Text(settings.percentMode.help)
            }
            .pickerStyle(.segmented)
            Picker("Meter follows", selection: $settings.meterSource) {
                ForEach(MeterSource.choices(for: store.accounts, keeping: settings.meterSource), id: \.self) { source in
                    Text(source.title).tag(source)
                }
            }
        } header: {
            Text("Percentage")
        } footer: {
            Text(Self.percentageFooter)
                .foregroundStyle(.secondary)
        }
    }

    private var appearance: some View {
        Section("Appearance") {
            Toggle("Turn orange near the limit", isOn: $settings.orangeNearLimit)
            Picker("Near the limit means", selection: $settings.warnAt) {
                ForEach(WarningThreshold.choices, id: \.self) { percent in
                    Text("\(percent)% used").tag(percent)
                }
            }
            Toggle(isOn: $settings.showName) {
                Text("Show account name")
                Text("Adds the active account’s name next to the icon")
            }
        }
    }
}

struct IconTile: View {
    let style: IconStyle
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary)
                    .frame(height: 56)
                    .overlay { preview }
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                    }
                Text(style.title)
                    .font(.caption)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    @ViewBuilder private var preview: some View {
        if style == .numberOnly {
            Text("61%")
                .font(.system(size: 13).monospacedDigit())
        } else {
            let display = MeterDisplay(
                style: style,
                fill: 0.61,
                secondFill: 0.35,
                percentText: nil,
                isNearLimit: false,
                isOrange: false,
                name: nil
            )
            Image(nsImage: MenuBarIconRenderer.image(for: .meter(display)))
                .resizable()
                .renderingMode(.template)
                .aspectRatio(contentMode: .fit)
                .frame(height: 24)
                .foregroundStyle(.primary)
        }
    }
}
