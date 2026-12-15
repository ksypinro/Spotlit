import UIKit

/// One row of the device list: device name (title), then room and type (subtitles).
/// Matched parts of each text are highlighted.
final class DeviceCell: UITableViewCell {

    static let reuseIdentifier = "DeviceCell"

    private static let highlightColor = UIColor.systemYellow.withAlphaComponent(0.45)

    private let nameLabel = UILabel()
    private let roomLabel = UILabel()
    private let typeLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        nameLabel.font = .preferredFont(forTextStyle: .headline)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = .label

        for label in [roomLabel, typeLabel] {
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .secondaryLabel
        }

        for label in [nameLabel, roomLabel, typeLabel] {
            label.numberOfLines = 0
        }

        let stack = UIStackView(arrangedSubviews: [nameLabel, roomLabel, typeLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: margins.topAnchor),
            stack.bottomAnchor.constraint(equalTo: margins.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with result: DeviceSearchResult) {
        nameLabel.attributedText = Self.highlighted(
            result.device.device.name,
            matches: result.nameMatches,
            style: .headline,
            color: .label
        )
        roomLabel.attributedText = Self.highlighted(
            result.device.roomName,
            matches: result.roomMatches,
            style: .subheadline,
            color: .secondaryLabel
        )
        typeLabel.attributedText = Self.highlighted(
            result.device.typeName,
            matches: result.typeMatches,
            style: .subheadline,
            color: .secondaryLabel
        )
    }

    private static func highlighted(
        _ text: String,
        matches: [Range<String.Index>],
        style: UIFont.TextStyle,
        color: UIColor
    ) -> NSAttributedString {
        let attributed = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: UIFont.preferredFont(forTextStyle: style),
                .foregroundColor: color,
            ]
        )
        for match in matches {
            attributed.addAttribute(.backgroundColor, value: highlightColor, range: NSRange(match, in: text))
        }
        return attributed
    }
}
