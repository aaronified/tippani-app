package io.github.aaronified.tippani.listen

/// Where each of the player's four custom buttons goes. Pure, so the placement is tested without Android.
///
/// Android Auto's small player has two slots for them, back and forward, and puts the rest in the overflow. The owner
/// wants rewind and the bookmark there: "the forward was supposed to be replaced by bookmark" (10 December 2026). The
/// phone's notification keeps the two jumps in those slots, as in the official app, and puts the speed and the
/// bookmark in the overflow.
enum class PlayerButton { BACK, FORWARD, SPEED, BOOKMARK }

enum class PlayerSlot { BACK, FORWARD, OVERFLOW }

data class Placement(val button: PlayerButton, val slot: PlayerSlot)

object ButtonPlan {
    /// The buttons in order, each in exactly one slot. [forCar]: the layout Android Auto shows.
    fun place(forCar: Boolean): List<Placement> =
        if (forCar) {
            car("back", "bookmark")
        } else {
            listOf(
                Placement(PlayerButton.BACK, PlayerSlot.BACK),
                Placement(PlayerButton.FORWARD, PlayerSlot.FORWARD),
                Placement(PlayerButton.SPEED, PlayerSlot.OVERFLOW),
                Placement(PlayerButton.BOOKMARK, PlayerSlot.OVERFLOW),
            )
        }

    /// What the session as a whole carries, which is what Android Auto reads. Media3 hands a legacy controller (and so
    /// Android Auto, which connects through the old media-browser service) only the session-wide preferences: one set
    /// for a single controller never reaches it. That is why the small player showed rewind and forward even though a
    /// car layout was set for the car's controller. The car's layout is therefore the session-wide one, and the phone's
    /// own notification controller is given the phone layout for itself.
    fun sessionWide(back: String = "back", forward: String = "bookmark"): List<Placement> = car(back, forward)

    /// The car's layout with the two slots given by the reader's choice (ADR-0109): [back] and [forward] are button names
    /// ("back", "forward", "speed", "bookmark"). A name not known, or the same button twice, falls back to the default
    /// pair; the buttons not chosen go to the overflow in their usual order.
    fun car(back: String, forward: String): List<Placement> {
        fun named(n: String) = PlayerButton.values().firstOrNull { it.name.equals(n, ignoreCase = true) }
        var b = named(back)
        var f = named(forward)
        if (b == null || f == null || b == f) {
            b = PlayerButton.BACK
            f = PlayerButton.BOOKMARK
        }
        return PlayerButton.values().map {
            Placement(
                it,
                when (it) {
                    b -> PlayerSlot.BACK
                    f -> PlayerSlot.FORWARD
                    else -> PlayerSlot.OVERFLOW
                },
            )
        }
    }
}
