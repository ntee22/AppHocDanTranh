package vn.hocdantranh.guzheng.data.book

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Seals downloaded pages; `label` is authenticated with the data, so files cannot be swapped. */
interface PageCipher {
    fun seal(data: ByteArray, label: String): ByteArray
    /** `null` when the file is damaged or was not sealed with this key and label. */
    fun open(sealed: ByteArray, label: String): ByteArray?
}

/** AES-GCM; the 12-byte nonce is stored in front of the ciphertext. */
class AesGcmPageCipher(private val key: () -> SecretKey) : PageCipher {
    override fun seal(data: ByteArray, label: String): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        cipher.updateAAD(label.toByteArray())
        return cipher.iv + cipher.doFinal(data)
    }

    override fun open(sealed: ByteArray, label: String): ByteArray? = runCatching {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, sealed, 0, NONCE))
        cipher.updateAAD(label.toByteArray())
        cipher.doFinal(sealed, NONCE, sealed.size - NONCE)
    }.getOrNull()

    companion object {
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val NONCE = 12

        /** The key never leaves the device's keystore, so copied files cannot be read elsewhere. */
        fun keystore(): AesGcmPageCipher = AesGcmPageCipher { keystoreKey() }

        private const val ALIAS = "hocdantranh.books.pages"

        @Synchronized
        private fun keystoreKey(): SecretKey {
            val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
            val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            generator.init(
                KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            return generator.generateKey()
        }
    }
}
