package com.budgetmane.app.notify

/**
 * A person on a `MessagingStyle` message or its `style.user`, copied out of the
 * notification so the extraction stays pure. [name] is the person's display name
 * (for an SMS app, the sender header or the saved contact name).
 */
data class PersonFields(val name: String?, val key: String?)

/** One `NotificationCompat.MessagingStyle.Message`, as plain data. */
data class StyleMessageFields(
    /** Null when the message has no sender person (the device user's own). */
    val sender: PersonFields?,
    val text: String?,
    val timestampMs: Long,
)

/**
 * Everything the extraction reads from one `StatusBarNotification`, filled by the
 * listener. [styleMessages] is null when the notification has no messaging style.
 */
data class NotificationFields(
    val sbnKey: String,
    val isGroupSummary: Boolean,
    val whenMs: Long,
    val postTimeMs: Long,
    val styleUser: PersonFields?,
    val styleMessages: List<StyleMessageFields>?,
    val title: String?,
    val bigText: String?,
    val text: String?,
)

/**
 * One message extracted from a notification, before matching. [seenKey] keys it in
 * the seen-set.
 */
data class ExtractedMessage(
    val address: String,
    val body: String,
    val receivedAtMs: Long,
    val seenKey: String,
)

/**
 * The one pure extraction function (AD-9 Fields). It does no parsing and no
 * filtering beyond what the platform contract says: a group summary yields nothing,
 * and a messaging-style message whose sender is null or equals `style.user` is the
 * device user's own and is skipped.
 */
object NotificationExtractor {
    /**
     * Whether a notification from [packageName] is considered at all (AD-9 Filter):
     * only the default SMS app's, and nothing when there is no default SMS app.
     */
    fun fromDefaultSmsApp(packageName: String, defaultPackage: String?): Boolean =
        defaultPackage != null && packageName == defaultPackage

    /**
     * The messages in [fields]. [firstSeenAt] returns the `receivedAtMs` stored for
     * a plain notification's seen-set key, so a re-post with a new `when` reuses the
     * first sighting's time.
     */
    fun extract(
        fields: NotificationFields,
        firstSeenAt: (String) -> Long? = { null },
    ): List<ExtractedMessage> {
        if (fields.isGroupSummary) return emptyList()
        val style = fields.styleMessages
        if (style != null) {
            return style.mapNotNull { message ->
                val sender = message.sender ?: return@mapNotNull null
                if (isUser(sender, fields.styleUser)) return@mapNotNull null
                val address = sender.name ?: return@mapNotNull null
                val body = message.text ?: return@mapNotNull null
                ExtractedMessage(
                    address = address,
                    body = body,
                    receivedAtMs = message.timestampMs,
                    seenKey = styleSeenKey(address, body, message.timestampMs),
                )
            }
        }
        val address = fields.title ?: return emptyList()
        val body = fields.bigText ?: fields.text ?: return emptyList()
        val key = plainSeenKey(fields.sbnKey, address, body)
        val receivedAt = firstSeenAt(key)
            ?: if (fields.whenMs != 0L) fields.whenMs else fields.postTimeMs
        return listOf(ExtractedMessage(address, body, receivedAt, key))
    }

    /** Seen-set key of a messaging-style message: `(address, body, receivedAtMs)`. */
    fun styleSeenKey(address: String, body: String, receivedAtMs: Long): String =
        "s$SEP$address$SEP$body$SEP$receivedAtMs"

    /** Seen-set key of a plain notification's message: `(sbn.key, address, body)`. */
    fun plainSeenKey(sbnKey: String, address: String, body: String): String =
        "p$SEP$sbnKey$SEP$address$SEP$body"

    /**
     * Whether [sender] is the device user. Persons rebuilt from notification extras
     * are new objects, so they compare by key when both have one, else by name.
     */
    private fun isUser(sender: PersonFields, user: PersonFields?): Boolean {
        if (user == null) return false
        if (sender.key != null && user.key != null) return sender.key == user.key
        return sender.key == null && user.key == null && sender.name == user.name
    }

    private const val SEP = '\u0000'
}
