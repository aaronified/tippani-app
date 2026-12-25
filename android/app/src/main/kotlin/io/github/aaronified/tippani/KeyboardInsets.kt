package io.github.aaronified.tippani

/// When to have Android send the window insets again, so a closed keyboard does not leave the page short (#433).
///
/// Flutter 3.47.7 keeps the insets it is given at the start of a keyboard animation and sends them to its view again
/// when the animation ends (`ImeSyncDeferringInsetsCallback.onEnd`). It keeps new ones only if they arrive after the
/// animation is prepared. When the closed keyboard's insets arrive before that, or not at all, the ones kept while the
/// keyboard was open are sent again, and every page stays cut off where the keyboard was (`flutter/flutter` 191156 and
/// 197777). Android does not know the view holds old insets, so it sends nothing more by itself.
///
/// [requestInsets] asks Android for a new pass over the whole window, with the insets as they are now. [post] must run
/// it later, not at once: a parent view hears that an animation ended before Flutter's view does, so an immediate pass
/// would be followed by Flutter's old insets.
class KeyboardInsets(
    private val imeType: Int,
    private val post: (Runnable) -> Unit,
    private val requestInsets: () -> Unit,
) {
    private val request = Runnable { requestInsets() }

    /// An insets animation of the types in [typeMask] has ended.
    fun animationEnded(typeMask: Int) {
        if (typeMask and imeType != 0) post(request)
    }

    /// The app is in front again (resumed, or its window has the focus): a page already left short is put right.
    fun cameBack() = post(request)
}
