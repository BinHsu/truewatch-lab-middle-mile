# Chapter 18 (optional part) = chapter 13 plus first-mile chapter 5: one TrueWatch monitor, as code, on the lab's own
# data in the trainee's workspace. It fires when a Beacon security finding arrives (the probe of chapter 17/18 makes
# them). No alert policy and no notification: the monitor's events are read in the console. Destroyed with
# `scripts/tf/tf.sh destroy 18` before chapter 17 is destroyed. Credentials only from the environment:
#   TRUEWATCH_ACCESS_TOKEN (API key secret) and TF_VAR_truewatch_end_point, e.g. https://<site>-openapi.truewatch.com
# There is no Terraform resource for a generated metric in this provider; that step stays in the console.
terraform {
  required_version = "~> 1.15"
  required_providers {
    truewatch = {
      source  = "TrueWatchTech/truewatch"
      version = "0.1.1"
    }
  }
  backend "local" {}
}

provider "truewatch" {
  end_point = var.truewatch_end_point
}

variable "trainee" {
  type = string
  validation {
    condition     = can(regex("^[a-z0-9]+$", var.trainee))
    error_message = "trainee must be lowercase letters and digits."
  }
}

variable "truewatch_end_point" {
  type        = string
  description = "Open API endpoint of the trainee's workspace site (no default: each reader's site differs)."
  validation {
    condition     = can(regex("^https://[a-z0-9.-]+$", var.truewatch_end_point))
    error_message = "truewatch_end_point must be an https URL without a path."
  }
}

locals {
  title = "[tw-mile-${var.trainee}-c18] Beacon finding arrived"
}

resource "truewatch_monitor" "finding" {
  type   = "trigger"
  status = 0
  # no "terraform" tag: chapter 5 puts it on a dashboard, and a tag belongs to the kind of object that used it first
  # (400 ft.TagScopeMismatch, seen 2026-12-31)
  tags               = ["tw-mile-${var.trainee}", "mile-week4"]
  alert_policy_uuids = []

  extend = jsonencode({
    isNeedCreateIssue = false
    issueLevelUUID    = ""
    needRecoverIssue  = false
  })

  json_script = {
    type                      = "simpleCheck"
    title                     = local.title
    message                   = "> A Beacon security finding reached the workspace (chapter 18). Join it to its span with queries/README.md."
    every                     = "1m"
    interval                  = 300
    recover_need_period_count = 2
    disable_check_end_time    = false
    group_by                  = []
    channels                  = []
    at_accounts               = []
    at_no_data_accounts       = []

    targets = [
      {
        alias = "Result"
        dql   = "E::re(`.*`):(count(`*`)) { df_source = 'beacon_security' }"
        qtype = "dql"
      },
    ]

    checker_opt = {
      info_event = false
      rules = [
        {
          condition_logic = "and"
          status          = "critical"
          conditions = [
            { alias = "Result", operator = ">=", operands = ["1"] },
          ]
        },
      ]
    }
  }
}

output "monitor_uuid" {
  value = truewatch_monitor.finding.uuid
}

output "title" {
  value = local.title
}
