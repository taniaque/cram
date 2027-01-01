enum CSV {
    enum Error: Swift.Error, Equatable {
        /// The file ends inside quotes, so its last row was cut off.
        case cutOff
    }

    static func parse(_ text: String) throws -> [[String]] {
        var scalars = Array(text.unicodeScalars)
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
        guard !scalars.isEmpty else { return [] }

        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var index = 0
        var inQuotes = false
        var endedWithRecordBreak = false

        func finishField() {
            row.append(field)
            field.removeAll(keepingCapacity: true)
        }

        func finishRow() {
            finishField()
            rows.append(row)
            row.removeAll(keepingCapacity: true)
        }

        while index < scalars.count {
            endedWithRecordBreak = false
            let character = scalars[index]
            if inQuotes {
                if character == "\"" {
                    if index + 1 < scalars.count, scalars[index + 1] == "\"" {
                        field.unicodeScalars.append("\"")
                        index += 2
                        continue
                    }
                    inQuotes = false
                    index += 1
                    continue
                }
                field.unicodeScalars.append(character)
                index += 1
                continue
            }

            if character == "\"" && field.isEmpty {
                inQuotes = true
            } else if character == "," {
                finishField()
            } else if character == "\r" || character == "\n" {
                finishRow()
                endedWithRecordBreak = true
                if character == "\r", index + 1 < scalars.count, scalars[index + 1] == "\n" {
                    index += 1
                }
            } else {
                field.unicodeScalars.append(character)
            }
            index += 1
        }

        if inQuotes { throw Error.cutOff }
        if !endedWithRecordBreak { finishRow() }
        return rows
    }
}
