///|
test "a supplied cursor must have one to eighteen digits" {
  assert_eq(@store.after(None), Ok(-1L))
  assert_eq(@store.after(Some("")), Err(""))
  assert_eq(@store.after(Some("0")), Ok(0L))
  assert_eq(@store.after(Some("123456789012345678")), Ok(123456789012345678L))
  let too_long = "1234567890123456789"
  assert_eq(@store.after(Some(too_long)), Err(too_long))
}
