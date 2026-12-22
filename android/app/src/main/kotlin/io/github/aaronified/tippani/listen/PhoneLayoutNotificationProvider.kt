package io.github.aaronified.tippani.listen

import android.os.Bundle
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaNotification
import androidx.media3.session.MediaSession
import com.google.common.collect.ImmutableList

/// The phone's notification, built from the phone's own button layout whatever the session carries.
///
/// Media3 ties the platform session, which Android Auto reads, to the buttons its notification controller holds, so the
/// two cannot differ through the session. Android Auto's small player wants rewind and bookmark in its two slots, and
/// the phone's notification wants the two jumps in theirs (as in the official app). So the session carries the car's
/// layout and this provider ignores what it is given and shows [phoneLayout]. Everything else is Media3's own provider.
class PhoneLayoutNotificationProvider(
    private val inner: MediaNotification.Provider,
    private val phoneLayout: () -> ImmutableList<CommandButton>,
) : MediaNotification.Provider {
    override fun createNotification(
        mediaSession: MediaSession,
        mediaButtonPreferences: ImmutableList<CommandButton>,
        actionFactory: MediaNotification.ActionFactory,
        onNotificationChangedCallback: MediaNotification.Provider.Callback,
    ): MediaNotification =
        inner.createNotification(mediaSession, phoneLayout(), actionFactory, onNotificationChangedCallback)

    override fun handleCustomCommand(session: MediaSession, action: String, extras: Bundle): Boolean =
        inner.handleCustomCommand(session, action, extras)
}
