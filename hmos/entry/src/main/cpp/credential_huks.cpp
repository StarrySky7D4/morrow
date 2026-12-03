#include <huks/native_huks_api.h>
#include <huks/native_huks_param.h>

#include <array>
#include <cstdint>
#include <mutex>

namespace {
constexpr char HTTP_KEY_ALIAS[] = "morrow.http.credential.aesgcm.v1";
constexpr char TLS_KEY_ALIAS[] = "morrow.tls.identity.aesgcm.v1";
constexpr char AUDIT_KEY_ALIAS[] = "morrow.library.audit.aesgcm.v1";
constexpr uint32_t TLS_DATA_KEY_SIZE = 32;
constexpr uint32_t AUDIT_SEED_SIZE = 32;
constexpr uint32_t NONCE_SIZE = 12;
constexpr uint32_t AAD_SIZE = 32;
constexpr uint32_t TAG_SIZE = 16;
constexpr uint32_t MAX_PLAINTEXT = 9216;

OH_Huks_Blob blob(const uint8_t *data, uint32_t size)
{
    return {size, const_cast<uint8_t *>(data)};
}

OH_Huks_Param number(OH_Huks_Tag tag, uint32_t value)
{
    OH_Huks_Param param{};
    param.tag = tag;
    param.uint32Param = value;
    return param;
}

OH_Huks_Param bytes(OH_Huks_Tag tag, const uint8_t *data, uint32_t size)
{
    OH_Huks_Param param{};
    param.tag = tag;
    param.blob = blob(data, size);
    return param;
}

class Params {
public:
    Params() = default;
    Params(const Params &) = delete;
    Params &operator=(const Params &) = delete;
    ~Params() { if (value_ != nullptr) OH_Huks_FreeParamSet(&value_); }

    bool build(const OH_Huks_Param *params, uint32_t count)
    {
        return OH_Huks_InitParamSet(&value_).errorCode == OH_HUKS_SUCCESS &&
            OH_Huks_AddParams(value_, params, count).errorCode == OH_HUKS_SUCCESS &&
            OH_Huks_BuildParamSet(&value_).errorCode == OH_HUKS_SUCCESS;
    }

    const OH_Huks_ParamSet *get() const { return value_; }

private:
    OH_Huks_ParamSet *value_ = nullptr;
};

bool ensureKey(const OH_Huks_Blob &alias)
{
    static std::mutex generation;
    const std::lock_guard<std::mutex> lock(generation);
    const auto exists = OH_Huks_IsKeyItemExist(&alias, nullptr).errorCode;
    if (exists == OH_HUKS_SUCCESS) return true;
    if (exists != OH_HUKS_ERR_CODE_ITEM_NOT_EXIST) return false;
    const OH_Huks_Param fields[] = {
        number(OH_HUKS_TAG_ALGORITHM, OH_HUKS_ALG_AES),
        number(OH_HUKS_TAG_KEY_SIZE, OH_HUKS_AES_KEY_SIZE_256),
        number(OH_HUKS_TAG_PURPOSE, OH_HUKS_KEY_PURPOSE_ENCRYPT | OH_HUKS_KEY_PURPOSE_DECRYPT),
        number(OH_HUKS_TAG_PADDING, OH_HUKS_PADDING_NONE),
        number(OH_HUKS_TAG_BLOCK_MODE, OH_HUKS_MODE_GCM),
    };
    Params params;
    return params.build(fields, sizeof(fields) / sizeof(fields[0])) &&
        OH_Huks_GenerateKeyItem(&alias, params.get(), nullptr).errorCode == OH_HUKS_SUCCESS;
}
int crypt(const OH_Huks_Blob &alias, int encrypt, const uint8_t *nonce, const uint8_t *aad,
    const uint8_t *input, uint32_t inputSize, uint8_t *output, uint32_t outputSize)
{
    if (nonce == nullptr || aad == nullptr || input == nullptr || output == nullptr ||
        (encrypt != 0 && encrypt != 1) || (!encrypt && inputSize <= TAG_SIZE)) return 0;
    const uint32_t plainSize = encrypt ? inputSize : inputSize - TAG_SIZE;
    if (plainSize == 0 || plainSize > MAX_PLAINTEXT ||
        outputSize != plainSize + (encrypt ? TAG_SIZE : 0)) return 0;

    if (encrypt && !ensureKey(alias)) return 0;
    const OH_Huks_Param fields[] = {
        number(OH_HUKS_TAG_ALGORITHM, OH_HUKS_ALG_AES),
        number(OH_HUKS_TAG_KEY_SIZE, OH_HUKS_AES_KEY_SIZE_256),
        number(OH_HUKS_TAG_PURPOSE, encrypt ? OH_HUKS_KEY_PURPOSE_ENCRYPT : OH_HUKS_KEY_PURPOSE_DECRYPT),
        number(OH_HUKS_TAG_PADDING, OH_HUKS_PADDING_NONE),
        number(OH_HUKS_TAG_BLOCK_MODE, OH_HUKS_MODE_GCM),
        bytes(OH_HUKS_TAG_NONCE, nonce, NONCE_SIZE),
        bytes(OH_HUKS_TAG_ASSOCIATED_DATA, aad, AAD_SIZE),
        bytes(OH_HUKS_TAG_AE_TAG, input + plainSize, encrypt ? 0 : TAG_SIZE),
    };
    Params params;
    const auto count = sizeof(fields) / sizeof(fields[0]) - (encrypt ? 1 : 0);
    if (!params.build(fields, count)) return 0;

    std::array<uint8_t, sizeof(uint64_t)> handleBytes{};
    OH_Huks_Blob handle{handleBytes.size(), handleBytes.data()};
    if (OH_Huks_InitSession(&alias, params.get(), &handle, nullptr).errorCode != OH_HUKS_SUCCESS) return 0;
    const auto in = blob(input, plainSize);
    OH_Huks_Blob out{outputSize, output};
    if (OH_Huks_FinishSession(&handle, params.get(), &in, &out).errorCode != OH_HUKS_SUCCESS) {
        (void)OH_Huks_AbortSession(&handle, nullptr);
        return 0;
    }
    return out.size == outputSize;
}
} // namespace

extern "C" int morrow_huks_http_credential(int encrypt, const uint8_t *nonce, const uint8_t *aad,
    const uint8_t *input, uint32_t inputSize, uint8_t *output, uint32_t outputSize)
{
    const auto alias = blob(reinterpret_cast<const uint8_t *>(HTTP_KEY_ALIAS), sizeof(HTTP_KEY_ALIAS) - 1);
    return crypt(alias, encrypt, nonce, aad, input, inputSize, output, outputSize);
}

extern "C" int morrow_huks_tls_key(int encrypt, const uint8_t *nonce, const uint8_t *aad,
    const uint8_t *input, uint32_t inputSize, uint8_t *output, uint32_t outputSize)
{
    if (inputSize != TLS_DATA_KEY_SIZE + (encrypt == 0 ? TAG_SIZE : 0)) return 0;
    const auto alias = blob(reinterpret_cast<const uint8_t *>(TLS_KEY_ALIAS), sizeof(TLS_KEY_ALIAS) - 1);
    return crypt(alias, encrypt, nonce, aad, input, inputSize, output, outputSize);
}

extern "C" int morrow_huks_library_audit_key(int encrypt, const uint8_t *nonce, const uint8_t *aad,
    const uint8_t *input, uint32_t inputSize, uint8_t *output, uint32_t outputSize)
{
    if (inputSize != AUDIT_SEED_SIZE + (encrypt == 0 ? TAG_SIZE : 0)) return 0;
    const auto alias = blob(reinterpret_cast<const uint8_t *>(AUDIT_KEY_ALIAS), sizeof(AUDIT_KEY_ALIAS) - 1);
    return crypt(alias, encrypt, nonce, aad, input, inputSize, output, outputSize);
}
