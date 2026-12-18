package `in`.truerp.truerp_shop

import androidx.core.content.FileProvider

/** Own subclass so it can't clash with a plugin's FileProvider. */
class UpdateFileProvider : FileProvider()
