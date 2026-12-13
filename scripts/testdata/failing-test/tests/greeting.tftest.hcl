# The assertion is wrong on purpose: check.sh must fail on a failing test.
run "greeting" {
  command = plan

  assert {
    condition     = output.greeting == "goodbye"
    error_message = "The greeting is not goodbye."
  }
}
