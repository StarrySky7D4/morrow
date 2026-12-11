package dev.morrow.morrow_studio

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** HTTP credentials are sealed by the trusted owner worker before reaching SQLite. */
internal object AndroidCredentialKey {
    private const val PROVIDER = "AndroidKeyStore"
    private const val ALIAS = "dev.morrow.workbench.http-credential.v1"
    private const val NONCE_BYTES = 12
    private const val TAG_BYTES = 16
    private const val MAX_PACKED_BYTES = 10 * 1024
    private val domain = "Morrow/http/credential/android-keystore/v1".toByteArray(Charsets.UTF_8)

    fun crypt(packed: ByteArray, decrypt: Boolean, qualify: Boolean): ByteArray {
        val alias = if (qualify) "$ALIAS.workbench-qualification.3" else ALIAS
        val keys = KeyStore.getInstance(PROVIDER).apply { load(null) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        if (decrypt) {
            require(packed.size in (NONCE_BYTES + TAG_BYTES + 1)..(MAX_PACKED_BYTES + NONCE_BYTES + TAG_BYTES))
            val key = checkNotNull(keys.getKey(alias, null) as? SecretKey)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(8 * TAG_BYTES, packed, 0, NONCE_BYTES))
            cipher.updateAAD(domain)
            return cipher.doFinal(packed, NONCE_BYTES, packed.size - NONCE_BYTES)
        }

        require(packed.size in 1..MAX_PACKED_BYTES)
        val key = if (keys.containsAlias(alias)) {
            checkNotNull(keys.getKey(alias, null) as? SecretKey)
        } else {
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).apply {
                init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setKeySize(256)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build())
            }.generateKey()
        }
        cipher.init(Cipher.ENCRYPT_MODE, key)
        cipher.updateAAD(domain)
        check(cipher.iv.size == NONCE_BYTES)
        return cipher.iv + cipher.doFinal(packed)
    }
}
