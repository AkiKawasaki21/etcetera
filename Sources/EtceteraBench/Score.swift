/// What happened to each cell after two example rows.
struct Score {
    /// Filled in without asking, and right.
    var right = 0
    /// Filled in without asking, and wrong. The number that matters most.
    var wrong = 0
    /// Asked, although an ordinary cell needed no question.
    var askedNeedlessly = 0
    /// Left empty because no rule was found for the column.
    var notLearned = 0
    /// Asked about a cell that really was odd.
    var askedRightly = 0
    /// Filled in an odd cell without asking. The value itself was what a person would enter.
    var missedWarning = 0

    var ordinary: Int { right + wrong + askedNeedlessly + notLearned }
    var silent: Int { right + wrong + missedWarning }
    var odd: Int { askedRightly + missedWarning }

    static func + (first: Score, second: Score) -> Score {
        Score(
            right: first.right + second.right, wrong: first.wrong + second.wrong,
            askedNeedlessly: first.askedNeedlessly + second.askedNeedlessly,
            notLearned: first.notLearned + second.notLearned, askedRightly: first.askedRightly + second.askedRightly,
            missedWarning: first.missedWarning + second.missedWarning)
    }
}
