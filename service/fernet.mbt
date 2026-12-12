///|
/// A Fernet key from the dedicated profile field. Reject other encodings
/// so a pasted passphrase or an optokens error cannot become a key.
priv struct Key {
  bytes : Bytes
}

///|
fn base64url(text : String) -> Bytes raise {
  let bytes = @base64.decode(text, url_safe=true)
  guard @base64.encode(bytes, url_safe=true, padding=true) == text else {
    fail("invalid encoding")
  }
  bytes
}

///|
async fn backup_key(field~ : String = "DOCKHAND_BACKUP_KEY") -> Key? {
  guard profile_field(field) is Some(text) else { return None }
  let bytes = base64url(text) catch { _ => return None }
  if bytes.length() == 32 {
    Some({ bytes, })
  } else {
    None
  }
}

///|
/// Fernet v0x80, with no expiry for retained copies. Sign the entire
/// binary frame including timestamp and IV with the first half of the key.
fn Key::seal(
  self : Key,
  message : Bytes,
  iv : Bytes,
  seconds : Int64,
) -> String raise {
  let pad = 16 - message.length() % 16
  let encrypted = @crypto.aes_cbc_encrypt(
    self.bytes[16:],
    iv,
    message + Bytes::make(pad, pad.to_byte()),
  )
  let body = @buffer.Buffer()
  body.write_byte(0x80)
  body.write_int64_be(seconds)
  body.write_bytesview(iv)
  body.write_bytesview(encrypted)
  let tag = @crypto.hmac(
    @crypto.SHA256::new(),
    self.bytes[:16],
    body.to_bytes(),
  )
  body.write_bytesview(Bytes::from_array(tag[:]))
  @base64.encode(body.to_bytes(), url_safe=true, padding=true)
}

///|
/// Check all tag bytes before any decryption. All errors are reported
/// alike at the archive boundary.
fn Key::unseal(self : Key, token : String) -> Bytes raise {
  let bytes = base64url(token)
  let end = bytes.length() - 32
  guard end >= 41 && bytes[0] == 0x80 && (end - 25) % 16 == 0 else {
    fail("invalid frame")
  }
  let tag = @crypto.hmac(@crypto.SHA256::new(), self.bytes[:16], bytes[:end])
  let mut diff = 0
  for i in 0..<32 {
    diff = diff | (tag[i].to_int() ^ bytes[end + i].to_int())
  }
  guard diff == 0 else { fail("invalid tag") }
  let plain = @crypto.aes_cbc_decrypt(
    self.bytes[16:],
    bytes[9:25],
    bytes[25:end],
  )
  let n = plain.length()
  let pad = plain[n - 1].to_int()
  guard pad >= 1 &&
    pad <= 16 &&
    plain.has_suffix(Bytes::make(pad, pad.to_byte())) else {
    fail("invalid padding")
  }
  plain[:n - pad].to_owned()
}
