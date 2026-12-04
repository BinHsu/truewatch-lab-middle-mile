# Offline: mocked TrueWatch provider, no token, no API call.
mock_provider "truewatch" {}

variables {
  trainee             = "t01"
  truewatch_end_point = "https://example-openapi.truewatch.com"
}

run "one_monitor_no_notification" {
  command = plan

  assert {
    condition     = output.title == "[tw-mile-t01-c18] Beacon finding arrived"
    error_message = "title carries tw-mile-t01-c18"
  }
  assert {
    condition     = length(truewatch_monitor.finding.alert_policy_uuids) == 0 && contains(truewatch_monitor.finding.tags, "tw-mile-t01")
    error_message = "no alert policy; tagged with the trainee"
  }
}

run "refuses_endpoint_with_path" {
  command = plan
  variables {
    truewatch_end_point = "https://example-openapi.truewatch.com/api"
  }
  expect_failures = [var.truewatch_end_point]
}
