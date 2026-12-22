package io.github.aaronified.tippani.listen

import androidx.media3.session.CommandButton
import io.github.aaronified.tippani.R

/// Which picture a jump button wears: a ring with the jump length in it, so the button says what it does (the owner,
/// 10 December 2026: "Jump icon: option 2. The number should change based on the rewind and forward seconds set in
/// settings."). One picture is drawn for each length the player settings offer (`ListenPrefs.jumpChoices` in
/// lib/listen/player/listen_prefs.dart; tool/gen_jump_icons.py draws them from the same list). A length that is not on the
/// list (a setting from another version, or by hand) gets the ring with no number, never the picture of a nearby length,
/// because a button that says 30 and jumps 25 is wrong.
object JumpIcons {
    /// The lengths there is a picture for, in seconds. Keep in step with `ListenPrefs.jumpChoices` and the generator.
    val SECONDS = intArrayOf(5, 10, 15, 30, 60, 120, 300)

    /// [seconds] when there is a picture for it, else null.
    fun listed(seconds: Int): Int? = seconds.takeIf { it in SECONDS }

    /// The notification and Android Auto picture for jumping back [seconds].
    fun notifBack(seconds: Int): Int = when (listed(seconds)) {
        5 -> R.drawable.ic_notif_replay_5
        10 -> R.drawable.ic_notif_replay_10
        15 -> R.drawable.ic_notif_replay_15
        30 -> R.drawable.ic_notif_replay_30
        60 -> R.drawable.ic_notif_replay_60
        120 -> R.drawable.ic_notif_replay_120
        300 -> R.drawable.ic_notif_replay_300
        else -> R.drawable.ic_notif_replay
    }

    /// The notification and Android Auto picture for jumping forward [seconds].
    fun notifForward(seconds: Int): Int = when (listed(seconds)) {
        5 -> R.drawable.ic_notif_forward_5
        10 -> R.drawable.ic_notif_forward_10
        15 -> R.drawable.ic_notif_forward_15
        30 -> R.drawable.ic_notif_forward_30
        60 -> R.drawable.ic_notif_forward_60
        120 -> R.drawable.ic_notif_forward_120
        300 -> R.drawable.ic_notif_forward_300
        else -> R.drawable.ic_notif_forward
    }

    /// The home-screen widget picture for jumping back [seconds].
    fun widgetBack(seconds: Int): Int = when (listed(seconds)) {
        5 -> R.drawable.ic_widget_replay_5
        10 -> R.drawable.ic_widget_replay_10
        15 -> R.drawable.ic_widget_replay_15
        30 -> R.drawable.ic_widget_replay_30
        60 -> R.drawable.ic_widget_replay_60
        120 -> R.drawable.ic_widget_replay_120
        300 -> R.drawable.ic_widget_replay_300
        else -> R.drawable.ic_widget_replay
    }

    /// The home-screen widget picture for jumping forward [seconds].
    fun widgetForward(seconds: Int): Int = when (listed(seconds)) {
        5 -> R.drawable.ic_widget_forward_5
        10 -> R.drawable.ic_widget_forward_10
        15 -> R.drawable.ic_widget_forward_15
        30 -> R.drawable.ic_widget_forward_30
        60 -> R.drawable.ic_widget_forward_60
        120 -> R.drawable.ic_widget_forward_120
        300 -> R.drawable.ic_widget_forward_300
        else -> R.drawable.ic_widget_forward
    }

    /// The meaning of the back button that Media3 passes to a controller that draws its own icon for it: Media3 has a
    /// picture for 5, 10, 15 and 30 seconds and a plain one for the rest.
    fun meaningBack(seconds: Int): Int = when (seconds) {
        5 -> CommandButton.ICON_SKIP_BACK_5
        10 -> CommandButton.ICON_SKIP_BACK_10
        15 -> CommandButton.ICON_SKIP_BACK_15
        30 -> CommandButton.ICON_SKIP_BACK_30
        else -> CommandButton.ICON_SKIP_BACK
    }

    /// The meaning of the forward button, as [meaningBack].
    fun meaningForward(seconds: Int): Int = when (seconds) {
        5 -> CommandButton.ICON_SKIP_FORWARD_5
        10 -> CommandButton.ICON_SKIP_FORWARD_10
        15 -> CommandButton.ICON_SKIP_FORWARD_15
        30 -> CommandButton.ICON_SKIP_FORWARD_30
        else -> CommandButton.ICON_SKIP_FORWARD
    }
}
