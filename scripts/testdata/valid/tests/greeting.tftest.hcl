run "greeting" {
  command = plan

  assert {
    condition     = output.greeting == "hello"
    error_message = "The greeting is not hello."
  }
}
