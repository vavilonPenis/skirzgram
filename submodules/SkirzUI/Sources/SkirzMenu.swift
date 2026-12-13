import UIKit

/// The decoration sheet. Opened by triple-tapping the chat tab, or directly
/// from any debug entry point. Edits the profile of one peer at a time.
public final class SkirzMenuController: UITableViewController {

    // MARK: - model

    private enum Row {
        case toggle(title: String, subtitle: String?, on: Bool, set: (Bool) -> Void)
        case value(title: String, value: String, placeholder: String, set: (String?) -> Void)
        case number(title: String, value: String, placeholder: String, set: (Double?) -> Void)
        case action(title: String, destructive: Bool, run: () -> Void)
        case info(title: String)
    }

    private enum Tab: Int, CaseIterable {
        case profile, balances, gifts, theme, reset

        var title: String {
            switch self {
            case .profile:  return "Профиль"
            case .balances: return "Балансы"
            case .gifts:    return "Подарки"
            case .theme:    return "Тема"
            case .reset:    return "Сброс"
            }
        }
    }

    private let peerId: Int64
    private var activeTab: Tab = .profile
    private var sections: [(header: String?, rows: [Row])] = []
    private let switcher = UISegmentedControl(items: Tab.allCases.map(\.title))
    private var observer: NSObjectProtocol?

    public init(peerId: Int64) {
        self.peerId = peerId
        super.init(style: .insetGrouped)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: - lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()

        title = "SkirzGram"
        view.backgroundColor = .systemGroupedBackground
        tableView.keyboardDismissMode = .onDrag

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(close))

        switcher.selectedSegmentIndex = activeTab.rawValue
        switcher.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        switcher.selectedSegmentTintColor = .systemBlue

        let header = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 52))
        switcher.frame = CGRect(x: 16, y: 8, width: view.bounds.width - 32, height: 34)
        switcher.autoresizingMask = [.flexibleWidth]
        header.addSubview(switcher)
        tableView.tableHeaderView = header

        observer = NotificationCenter.default.addObserver(
            forName: SkirzStore.changedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reload()
        }

        reload()
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    @objc private func tabChanged() {
        activeTab = Tab(rawValue: switcher.selectedSegmentIndex) ?? .profile
        reload()
    }

    // MARK: - presentation

    public static func present(from presenter: UIViewController, peerId: Int64) {
        let menu = SkirzMenuController(peerId: peerId)
        let nav = UINavigationController(rootViewController: menu)
        nav.modalPresentationStyle = .formSheet
        presenter.present(nav, animated: true)
    }

    /// Walks to the top-most presented controller so a call site never has to
    /// hand in a presenter. Used by the tab-bar hook, which has no view of its
    /// own to dig through.
    public static func presentFromTop(peerId: Int64) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first,
              var top = window.rootViewController
        else { return }

        while let presented = top.presentedViewController {
            top = presented
        }
        present(from: top, peerId: peerId)
    }

    // MARK: - data

    private var profile: SkirzProfile {
        SkirzStore.shared.profile(for: peerId) ?? SkirzProfile()
    }

    private func edit(_ block: (inout SkirzProfile) -> Void) {
        SkirzStore.shared.mutate(peerId) { block(&$0) }
    }

    private func reload() {
        let current = profile
        switch activeTab {
        case .profile:  sections = profileSections(current)
        case .balances: sections = balanceSections(current)
        case .gifts:    sections = giftSections(current)
        case .theme:    sections = themeSections(current)
        case .reset:    sections = resetSections()
        }
        tableView.reloadData()
    }

    private func profileSections(_ profile: SkirzProfile) -> [(String?, [Row])] {
        var rows: [Row] = []

        rows.append(.toggle(title: "Галочка Telegram", subtitle: "Premium рядом с именем",
                            on: profile.premium) { [weak self] value in
            self?.edit { $0.premium = value }
        })
        rows.append(.toggle(title: "Верификация", subtitle: "Синяя галочка",
                            on: profile.verified) { [weak self] value in
            self?.edit { $0.verified = value }
        })

        rows.append(.value(title: "Номер профиля",
                           value: profile.phone ?? "",
                           placeholder: "+7… или +888…") { [weak self] text in
            guard let self else { return }
            if let text, !text.isEmpty {
                guard let clean = SkirzRuntime.sanitizePhone(text) else {
                    self.alert("Проверь номер", "Формат: + и 7–15 цифр.")
                    return
                }
                self.edit { $0.phone = clean }
            } else {
                self.edit { $0.phone = nil }
            }
        })

        rows.append(.value(title: "Юзернейм",
                           value: profile.username.map { "@" + $0 } ?? "",
                           placeholder: "@username") { [weak self] text in
            guard let self else { return }
            let clean = (text ?? "").trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
            self.edit { $0.username = clean.isEmpty ? nil : clean }
        })

        rows.append(.value(title: "Часы работы",
                           value: profile.workHours ?? "",
                           placeholder: "10:00–20:00") { [weak self] text in
            let clean = (text ?? "").trimmingCharacters(in: .whitespaces)
            self?.edit { $0.workHours = clean.isEmpty ? nil : clean }
        })

        var ratingRows: [Row] = []
        let rating = profile.rating
        ratingRows.append(.number(title: "Уровень", value: rating.map { "\($0.level)" } ?? "",
                                  placeholder: "пусто — настоящий") { [weak self] value in
            guard let self else { return }
            self.edit { profile in
                var r = profile.rating ?? SkirzRating()
                if let value { r.level = Int(value) } else { profile.rating = nil; return }
                profile.rating = r
            }
        })
        ratingRows.append(.number(title: "Баллы", value: rating.map { "\($0.points)" } ?? "",
                                  placeholder: "текущие") { [weak self] value in
            self?.edit { profile in
                var r = profile.rating ?? SkirzRating()
                r.points = Int(value ?? 0)
                if r.levelStart > r.points { r.levelStart = r.points }
                profile.rating = r
            }
        })
        ratingRows.append(.number(title: "Начало уровня", value: rating.map { "\($0.levelStart)" } ?? "",
                                  placeholder: "от нуля") { [weak self] value in
            self?.edit { profile in
                var r = profile.rating ?? SkirzRating()
                r.levelStart = Int(value ?? 0)
                profile.rating = r
            }
        })
        ratingRows.append(.number(title: "Следующий порог", value: rating?.nextThreshold.map { "\($0)" } ?? "",
                                  placeholder: "без порога") { [weak self] value in
            self?.edit { profile in
                var r = profile.rating ?? SkirzRating()
                if let value, r.levelStart >= Int(value) {
                    r.nextThreshold = nil
                } else {
                    r.nextThreshold = value.map { Int($0) }
                }
                profile.rating = r
            }
        })
        ratingRows.append(.number(title: "Обновится через, дней",
                                  value: rating?.daysLeft.map { "\($0)" } ?? "",
                                  placeholder: "0–365") { [weak self] value in
            self?.edit { profile in
                var r = profile.rating ?? SkirzRating()
                r.daysLeft = value.map { min(365, max(0, Int($0))) }
                profile.rating = r
            }
        })

        return [("Оформление", rows), ("Рейтинг Telegram", ratingRows)]
    }

    private func balanceSections(_ profile: SkirzProfile) -> [(String?, [Row])] {
        var rows: [Row] = []

        rows.append(.number(title: "Баланс звёзд",
                            value: profile.stars.map { String(format: "%.0f", $0) } ?? "",
                            placeholder: "настоящий") { [weak self] value in
            self?.edit { $0.stars = value }
        })
        rows.append(.number(title: "Баланс GRAM",
                            value: profile.gram.map { String(format: "%.2f", $0) } ?? "",
                            placeholder: "настоящий") { [weak self] value in
            self?.edit { $0.gram = value }
        })

        var txRows: [Row] = []
        txRows.append(.action(title: "Добавить операцию звёзд", destructive: false) { [weak self] in
            self?.addTransaction(kind: .stars)
        })
        txRows.append(.action(title: "Добавить операцию GRAM", destructive: false) { [weak self] in
            self?.addTransaction(kind: .gram)
        })

        let existing = profile.transactions.sorted { $0.date > $1.date }
        for tx in existing.prefix(12) {
            let sign = tx.amount >= 0 ? "+" : "−"
            let value = String(format: "%@%.0f %@", sign, abs(tx.amount), tx.kind.title)
            txRows.append(.info(title: "\(value) · \(Self.formatter.string(from: tx.date))"))
        }

        return [("Балансы", rows), ("Операции", txRows)]
    }

    private func giftSections(_ profile: SkirzProfile) -> [(String?, [Row])] {
        var rows: [Row] = []

        rows.append(.action(title: "Добавить NFT-подарки", destructive: false) { [weak self] in
            self?.addGifts()
        })
        rows.append(.action(title: "Оформить фон карточки", destructive: false) { [weak self] in
            self?.editCard()
        })

        var listRows: [Row] = []
        for gift in profile.gifts.sorted(by: { $0.addedAt > $1.addedAt }).prefix(20) {
            let scheduled = gift.scheduledFor.map { " · " + Self.formatter.string(from: $0) } ?? ""
            let hasCard = gift.card == nil ? "" : " · фон"
            listRows.append(.info(title: gift.title + hasCard + scheduled))
        }
        if listRows.isEmpty {
            listRows.append(.info(title: "Пока пусто"))
        }
        listRows.append(.action(title: "Очистить мои подарки", destructive: true) { [weak self] in
            self?.edit { $0.gifts.removeAll() }
        })

        return [("Действия", rows), ("Мои подарки", listRows)]
    }

    private func themeSections(_ profile: SkirzProfile) -> [(String?, [Row])] {
        let theme = profile.theme ?? SkirzTheme.default
        var rows: [Row] = []

        rows.append(.value(title: "Верх градиента", value: theme.topHex, placeholder: "#1E2A38") { [weak self] text in
            guard let hex = text, SkirzColor.parse(hex) != nil else { return }
            self?.edit { p in var t = p.theme ?? .default; t.topHex = hex; p.theme = t }
        })
        rows.append(.value(title: "Низ градиента", value: theme.bottomHex, placeholder: "#0B1116") { [weak self] text in
            guard let hex = text, SkirzColor.parse(hex) != nil else { return }
            self?.edit { p in var t = p.theme ?? .default; t.bottomHex = hex; p.theme = t }
        })
        rows.append(.value(title: "Цвет текста", value: theme.textHex, placeholder: "#E8F0F4") { [weak self] text in
            guard let hex = text, SkirzColor.parse(hex) != nil else { return }
            self?.edit { p in var t = p.theme ?? .default; t.textHex = hex; p.theme = t }
        })

        var actions: [Row] = []
        actions.append(.action(title: "Пресет: ночь", destructive: false) { [weak self] in
            self?.edit { $0.theme = SkirzTheme(topHex: "#1E2A38", bottomHex: "#0B1116") }
        })
        actions.append(.action(title: "Пресет: закат", destructive: false) { [weak self] in
            self?.edit { $0.theme = SkirzTheme(topHex: "#E07A4F", bottomHex: "#3A1B2E") }
        })
        actions.append(.action(title: "Пресет: лёд", destructive: false) { [weak self] in
            self?.edit { $0.theme = SkirzTheme(topHex: "#4FC3E0", bottomHex: "#0B1A22") }
        })

        return [("Цвета и фон профиля", rows), ("Пресеты", actions)]
    }

    private func resetSections() -> [(String?, [Row])] {
        [
            ("Очистка", [
                .action(title: "Очистить профиль «\(peerId == 0 ? "мой" : String(peerId))»",
                        destructive: true) { [weak self] in
                    guard let self else { return }
                    self.confirm("Очистить оформление?",
                                 "Локальные настройки этого профиля будут удалены.") {
                        SkirzStore.shared.reset(peerId: self.peerId)
                    }
                },
                .action(title: "Очистить всё оформление", destructive: true) { [weak self] in
                    guard let self else { return }
                    self.confirm("Очистить всё?",
                                 "Будут удалены локальные настройки всех профилей.") {
                        SkirzStore.shared.resetAll()
                    }
                },
            ]),
            ("Сборка", [
                .info(title: "SkirzGram · \(SkirzAccess.badgeText)"),
                .info(title: "Без активации, без бота, без сервера"),
            ]),
        ]
    }

    // MARK: - editors

    private func addGifts() {
        prompt(title: "Добавить NFT-подарки",
               message: "Ссылки t.me/nft/… или slug через пробел или новую строку.",
               placeholder: "PlushPepe-1",
               keyboard: .default,
               multiline: true) { [weak self] text in
            guard let self, let text else { return }
            let tokens = text.split(whereSeparator: { $0.isWhitespace || $0 == "," })
            guard !tokens.isEmpty, tokens.count <= 100 else {
                self.alert("Проверь список", "От 1 до 100 ссылок.")
                return
            }
            var slugs: [String] = []
            for token in tokens {
                guard let slug = SkirzRuntime.giftSlug(from: String(token)) else {
                    self.alert("Проверь ссылки", "Не разобрал: \(token)")
                    return
                }
                slugs.append(slug)
            }
            self.edit { profile in
                for slug in slugs where !profile.gifts.contains(where: { $0.slug == slug }) {
                    profile.gifts.append(SkirzGift(slug: slug, title: slug))
                }
            }
        }
    }

    private func editCard() {
        let profile = self.profile
        guard !profile.gifts.isEmpty else {
            alert("Нет подарков", "Сначала добавь NFT-подарки.")
            return
        }
        let sheet = UIAlertController(title: "Фон карточки", message: "Выбери подарок", preferredStyle: .actionSheet)
        for gift in profile.gifts.prefix(10) {
            sheet.addAction(UIAlertAction(title: gift.title, style: .default) { [weak self] _ in
                self?.edit { profile in
                    guard let index = profile.gifts.firstIndex(where: { $0.id == gift.id }) else { return }
                    profile.gifts[index].card = profile.gifts[index].card ?? SkirzCardTheme.default
                }
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func addTransaction(kind: SkirzTxKind) {
        prompt(title: "Добавить операцию",
               message: "Сумма: +100 или -25",
               placeholder: "+100",
               keyboard: .numbersAndPunctuation,
               multiline: false) { [weak self] text in
            guard let self, let text else { return }
            let normalized = text.replacingOccurrences(of: "−", with: "-")
            guard let amount = Double(normalized), amount != 0 else {
                self.alert("Проверь сумму", "Пример: +100 или -25")
                return
            }
            self.edit { $0.transactions.append(SkirzTx(kind: kind, amount: amount)) }
        }
    }

    // MARK: - alerts

    private func prompt(title: String,
                        message: String?,
                        placeholder: String?,
                        keyboard: UIKeyboardType,
                        multiline: Bool,
                        completion: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = placeholder
            field.keyboardType = keyboard
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { _ in
            completion(alert.textFields?.first?.text)
        })
        present(alert, animated: true)
        _ = multiline // the alert field is single-line; the parser splits on whitespace anyway
    }

    private func alert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Ок", style: .default))
        present(alert, animated: true)
    }

    private func confirm(_ title: String, _ message: String, run: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Очистить", style: .destructive) { _ in run() })
        present(alert, animated: true)
    }

    // MARK: - table

    public override func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].rows.count
    }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].header
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.font = .systemFont(ofSize: 15)
        cell.detailTextLabel?.font = .systemFont(ofSize: 12)
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.selectionStyle = .none

        switch sections[indexPath.section].rows[indexPath.row] {
        case let .toggle(title, subtitle, on, set):
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = subtitle
            let toggle = UISwitch()
            toggle.isOn = on
            toggle.onTintColor = .systemBlue
            toggle.addAction(UIAction { _ in set(toggle.isOn) }, for: .valueChanged)
            cell.accessoryView = toggle

        case let .value(title, value, placeholder, set):
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = value.isEmpty ? placeholder : value
            cell.detailTextLabel?.textColor = value.isEmpty ? .tertiaryLabel : .secondaryLabel
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
            cell.tag = 1
            _ = set

        case let .number(title, value, placeholder, set):
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = value.isEmpty ? placeholder : value
            cell.detailTextLabel?.textColor = value.isEmpty ? .tertiaryLabel : .secondaryLabel
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
            cell.tag = 2
            _ = set

        case let .action(title, destructive, _):
            cell.textLabel?.text = title
            cell.textLabel?.textColor = destructive ? .systemRed : .systemBlue
            cell.selectionStyle = .default
            cell.tag = 3

        case let .info(title):
            cell.textLabel?.text = title
            cell.textLabel?.font = .systemFont(ofSize: 13)
            cell.textLabel?.textColor = .secondaryLabel
            cell.textLabel?.numberOfLines = 2
        }

        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].rows[indexPath.row] {
        case let .value(title, value, placeholder, set):
            prompt(title: title,
                   message: "Пустое поле вернёт настоящее значение.",
                   placeholder: placeholder,
                   keyboard: .default,
                   multiline: false) { text in set(text) }
            _ = value

        case let .number(title, value, placeholder, set):
            prompt(title: title,
                   message: "Пустое поле вернёт настоящее значение.",
                   placeholder: placeholder,
                   keyboard: .numbersAndPunctuation,
                   multiline: false) { text in
                if let text, !text.isEmpty {
                    guard let parsed = Double(text.replacingOccurrences(of: ",", with: ".")) else { return }
                    set(parsed)
                } else {
                    set(nil)
                }
            }
            _ = value

        case let .action(_, _, run):
            run()

        case .toggle, .info:
            break
        }
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()
}
