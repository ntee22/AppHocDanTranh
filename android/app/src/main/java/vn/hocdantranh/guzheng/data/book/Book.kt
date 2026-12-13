package vn.hocdantranh.guzheng.data.book

import android.content.Context
import org.json.JSONArray

/**
 * A book sold inside the app. The cover and the first [previewPageCount] pages ship with the
 * app (assets/book); every later page stays on the server until it is bought.
 * Mirrors iOS `Book.swift`.
 */
data class Book(
    val id: String,
    val productId: String,
    val title: String,
    val pageCount: Int,
    val previewPageCount: Int,
) {
    fun previewAsset(page: Int): String? =
        if (page in 1..previewPageCount) "book/preview-%03d.jpg".format(page) else null

    companion object {
        val CO_TRANH = Book(
            id = "co_tranh",
            productId = "book_cotranh",
            title = "Giáo trình Cổ Tranh",
            pageCount = 113,
            previewPageCount = 9,
        )
    }
}

enum class TocLevel { LESSON, ITEM }

data class TocEntry(val title: String, val page: Int, val level: TocLevel)

object BookToc {
    /** Pages are where each title really is; the printed contents is one page off for a few songs. */
    fun parse(json: String): List<TocEntry> = runCatching {
        val array = JSONArray(json)
        List(array.length()) { i ->
            val item = array.getJSONObject(i)
            TocEntry(
                title = item.getString("title"),
                page = item.getInt("page"),
                level = if (item.optString("level") == "lesson") TocLevel.LESSON else TocLevel.ITEM,
            )
        }
    }.getOrDefault(emptyList())

    fun bundled(context: Context): List<TocEntry> = runCatching {
        parse(context.assets.open("book/toc.json").bufferedReader().use { it.readText() })
    }.getOrDefault(emptyList())

    fun current(entries: List<TocEntry>, page: Int): TocEntry? = entries.lastOrNull { it.page <= page }
}
