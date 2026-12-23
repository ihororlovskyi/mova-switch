/// What to do with the word that has just been finished.
public enum Decision: Equatable, Sendable {
  case keep(KeepReason)
  /// The word was typed in the wrong layout: delete `deleteCount` characters,
  /// type `replacement` and switch to the layout `targetLayoutID`.
  case replace(replacement: String, deleteCount: Int, targetLayoutID: String)
  /// Plausible in both layouts: stays for now, the next word decides (see HeldWords).
  case hold(replacement: String)
}

public enum KeepReason: Equatable, Sendable {
  case tooShort
  case unmappedKey
  case containsDigit
  case validInCurrentLayout
  case mixedCase
  case abbreviation
  case notLettersInOtherLayout
  case unknownInBothLayouts
}

/// Pure wrong-layout detector: key presses in, decision out. No state, no I/O.
public enum Detector {
  /// Shortest word, in letters, the detector judges on its own.
  public static let minimumLetters = 2
  /// All-caps words up to this length are treated as abbreviations (API, NASA, ЗСУ).
  public static let abbreviationLength = 4

  private static let apostrophes: Set<Unicode.Scalar> = ["'", "\u{2019}", "\u{02BC}"]
  private static let trailingPunctuation: Set<Unicode.Scalar> = [".", ",", "!", "?", ";", ":"]

  public static func decide(
    strokes: [KeyStroke],
    current: KeyMap,
    alternative: KeyMap,
    lexicon: Lexicon
  ) -> Decision {
    guard let typed = current.render(strokes), let other = alternative.render(strokes) else {
      return .keep(.unmappedKey)
    }
    if typed.unicodeScalars.contains(where: { ("0"..."9").contains($0) }) {
      return .keep(.containsDigit)
    }
    // Judged as typed: in the other layout a capital may turn into punctuation.
    if hasInnerCapital(typed) { return .keep(.mixedCase) }

    let typedCore = trimmedToLetters(typed, language: current.language)
    let otherWord = coreAllowingTrailingPunctuation(other, language: alternative.language)
    // A single capital starts a sentence; longer all-caps words may be abbreviations.
    if let otherWord, !hasInnerCapital(otherWord),
       otherWord.count == 1 || otherWord != otherWord.uppercased(),
       typedCore.count <= 1 || typedCore != typedCore.uppercased() {
      if ShortWords.isAmbiguous(otherWord, in: alternative.language) {
        return .hold(replacement: other)
      }
      if ShortWords.isCertain(otherWord, in: alternative.language) {
        return .replace(replacement: other, deleteCount: strokes.count, targetLayoutID: alternative.id)
      }
    }

    // Any other word that is fine as typed stays, whatever the other layout would give.
    if isWordShape(typedCore, language: current.language),
       lexicon.isWord(typedCore, in: current.language) {
      return .keep(.validInCurrentLayout)
    }

    guard let otherCore = otherWord,
          isWordShape(otherCore, language: alternative.language) else {
      return .keep(.notLettersInOtherLayout)
    }
    let letterCount = otherCore.unicodeScalars.filter { alternative.language.isLetter($0) }.count
    guard letterCount >= minimumLetters else { return .keep(.tooShort) }
    if hasInnerCapital(otherCore) { return .keep(.mixedCase) }
    if letterCount <= abbreviationLength, otherCore == otherCore.uppercased() {
      return .keep(.abbreviation)
    }
    guard lexicon.isWord(otherCore, in: alternative.language) else {
      return .keep(.unknownInBothLayouts)
    }
    return .replace(replacement: other, deleteCount: strokes.count, targetLayoutID: alternative.id)
  }

  /// Letters with apostrophes only between letters (п'ять, don't).
  static func isWordShape(_ word: String, language: Language) -> Bool {
    let scalars = Array(word.unicodeScalars)
    guard let first = scalars.first, let last = scalars.last,
          language.isLetter(first), language.isLetter(last) else { return false }
    return scalars.allSatisfy { language.isLetter($0) || apostrophes.contains($0) }
  }

  /// Drops non-letters from both ends: "hello," -> "hello".
  static func trimmedToLetters(_ text: String, language: Language) -> String {
    let scalars = Array(text.unicodeScalars)
    guard let start = scalars.firstIndex(where: language.isLetter),
          let end = scalars.lastIndex(where: language.isLetter) else { return "" }
    var view = String.UnicodeScalarView()
    view.append(contentsOf: scalars[start...end])
    return String(view)
  }

  /// "привіт." -> "привіт"; nil when punctuation is anywhere but the end.
  static func coreAllowingTrailingPunctuation(_ text: String, language: Language) -> String? {
    var scalars = Array(text.unicodeScalars)
    while let last = scalars.last, trailingPunctuation.contains(last) { scalars.removeLast() }
    var view = String.UnicodeScalarView()
    view.append(contentsOf: scalars)
    return view.isEmpty ? nil : String(view)
  }

  /// camelCase and similar: a capital after the first letter in a word that is not all caps.
  static func hasInnerCapital(_ word: String) -> Bool {
    guard word != word.uppercased() else { return false }
    return word.dropFirst().contains { $0.isUppercase }
  }
}
