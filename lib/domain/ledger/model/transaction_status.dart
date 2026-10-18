/// A transaction's review state. Stored by [name]. Manual entries are
/// [manual]; imports start as [auto] or [review].
enum TransactionStatus { auto, review, ignored, manual }
