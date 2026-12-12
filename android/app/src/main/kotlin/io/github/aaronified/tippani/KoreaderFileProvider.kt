package io.github.aaronified.tippani

import androidx.core.content.FileProvider

/// The FileProvider that hands a downloaded book to KOReader (see KoreaderChannel.open). A class of its own, as
/// ClipFileProvider is, so two providers in one manifest never share a name.
class KoreaderFileProvider : FileProvider()
