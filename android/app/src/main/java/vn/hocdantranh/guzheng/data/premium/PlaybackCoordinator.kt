package vn.hocdantranh.guzheng.data.premium

/** Keeps the lesson video and the backing beat from playing at once: starting one pauses the other. */
object PlaybackCoordinator {
    private val pausers = mutableMapOf<String, () -> Unit>()

    fun register(id: String, pause: () -> Unit) {
        pausers[id] = pause
    }

    fun unregister(id: String) {
        pausers.remove(id)
    }

    fun didStartPlaying(id: String) {
        pausers.filterKeys { it != id }.values.forEach { it() }
    }
}
