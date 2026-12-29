# NordFrakt integrations

Classic BizTalk integration patterns rebuilt on Azure Logic Apps Standard.

[![Tests](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/tests.yml/badge.svg)](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/tests.yml)
[![Logic App test](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/logic-app-test.yml/badge.svg)](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/logic-app-test.yml)

NordFrakt is a fictional Swedish logistics company. Two suppliers send invoices in completely different formats: one sends XML, the other a flat file with many invoices. The integration checks every invoice, translates it to one standard format and books it in the ERP. When something goes wrong, the supplier gets a report, or the invoice is tried again automatically.

Every outside system is simulated and everything runs on one computer, so the project costs nothing to run.

| Version | What it adds | Status |
|---|---|---|
| 1 | Receive pipelines, business rules, ERP booking, error handling and retries | Done |
| 2 | Manager approval with a simulated digital ID, and undo of the ERP booking | Planned |
| 3 | Bank payment (ISO 20022) and a receipt to the supplier | Planned |

## How it works

![Version 1: an invoice file goes through a receive pipeline, a check of the business rules, a check in the company register and a booking in the ERP, and the original file is archived. Invoices that are not valid, break a rule or come from a company that is not active get a report in the error folder. If a system is down, the invoice waits in the retry folder.](docs/images/version-1.png)

There are four workflows:

| Workflow | What it does |
|---|---|
| `receive-supplier-a` | Picks up an XML file, validates it and maps it to the standard invoice |
| `receive-supplier-b` | Decodes a flat file, splits it into single invoices and maps each one |
| `process-invoice` | The main orchestration: business rules, company register, ERP |
| `retry-invoices` | Every 2 minutes, tries the invoices that failed because a system was down |

`callback-test` is a small extra workflow that proves the pause and callback pattern for version 2.

### The receive pipelines

![Receive pipelines: supplier A's XML is validated, mapped to the standard invoice and validated again. Supplier B's flat file is decoded, split into single invoices, mapped and validated. Both continue to the main orchestration.](docs/images/receive-pipelines.png)

Both pipelines end in the same standard invoice, so the orchestration never needs to know which supplier sent it. A new supplier needs its own schema, map and pipeline, but the orchestration, the rules and the ERP stay the same.

### When something goes wrong

| What happened | Result |
|---|---|
| The file or the invoice is not valid | Report in `/error` |
| The invoice breaks a business rule, or the company is not active | Report in `/error` with **all** the reasons |
| One invoice in supplier B's file is bad | Report for that invoice. The others are booked |
| A system is down | The orchestration tries 5 times. Then the invoice waits in `/retry` until the system is back |
| The same invoice arrives twice | The ERP answers "already booked", so it is never booked twice |

A report looks like this:

```
File A-1002.xml from supplier-a could not be processed.
Step: Validate_supplier_invoice

- The 'http://nordic-paper.test/invoice:Issued' element is invalid - The value '04/01/2027' is invalid
  according to its datatype 'http://www.w3.org/2001/XMLSchema:date'
```

The original file always moves to `/archive`.

## BizTalk to Azure

| BizTalk | In this project |
|---|---|
| SFTP receive location | Built-in SFTP trigger |
| XML validator | XML Validation action with an XSD |
| Flat file disassembler with tag identifiers | Flat File Decoding action with the same kind of schema |
| Debatching, recoverable interchange | For each with its own error handling per invoice |
| BizTalk map | Transform XML action with an XSLT map |
| Business Rules Engine | Azure Function in C# with unit tests |
| Call Orchestration | A workflow that calls another workflow |
| Scope with exception handler | Scope with "run after" steps |
| Suspended messages | `/error` with a report, `/retry` with automatic retries |
| Binding file and SSO configuration | `connections.json`, `parameters.json` and app settings |
| Correlation set | HTTP Webhook action, proved in `callback-test`, used in version 2 |
| Compensating transaction | Version 2: the simulated ERP can already cancel a booking |

## Technology

Azure Logic Apps Standard · Azure Functions (C#, .NET 10) · XSD and XSLT · Python and FastAPI · Docker Compose · SFTP · GitHub Actions · xUnit and pytest

## Run it yourself

You need Windows, Docker Desktop, VS Code with the **Azure Logic Apps (Standard)** extension, the .NET 10 SDK and Azure Functions Core Tools v4.

1. Clone the project and create your own settings files. Git ignores them:

   ```powershell
   Copy-Item infra\.env.example infra\.env
   Copy-Item logicapps\nordfrakt-invoices\local.settings.example.json logicapps\nordfrakt-invoices\local.settings.json
   Copy-Item functions\InvoiceRules\local.settings.example.json functions\InvoiceRules\local.settings.json
   ```

   Choose a password in `infra\.env` and put the same one in the Logic App's `local.settings.json`.

2. Give your computer the name `nordfrakt.test`. In PowerShell as administrator:

   ```powershell
   Add-Content "$env:SystemRoot\System32\drivers\etc\hosts" "`r`n127.0.0.1 nordfrakt.test" -Encoding ascii
   ```

   The HTTP Webhook action refuses addresses with `localhost`, so all simulated systems use this name.

3. Open `logicapps\logicapps.code-workspace` in VS Code and type this in its terminal. Use `project stop` when you are done:

   ```powershell
   project start
   ```

4. Choose **Terminal > Run Task** and pick a test:

   | Task | What it checks |
   |---|---|
   | Test both suppliers | One file from each supplier ends up as three bookings in the ERP |
   | Test the orchestration | Booked, already booked, rejected, and ERP down |
   | Test all errors | Error reports, retries after an outage, and the archive |

You can look in the ERP at http://localhost:8010/docs and in the company register at http://localhost:8011/docs.

## Automatic tests

![GitHub Actions: every push runs the C# and Python tests. A push to main also starts the real Logic App, approves one invoice and rejects another. A release step is planned.](docs/images/ci-cd.png)

GitHub Actions starts the real Logic App on a Windows machine, but without an SFTP server. The three tests with supplier files therefore run locally for now.

## Design decisions

- **A standard invoice in the middle.** Direct maps would be simpler with one receiver, but the rules, the ERP and later the bank all read the same format.
- **"Rejected" and "failed" are different.** Rejected means the supplier must correct the invoice. Failed means a system had a problem, so the same invoice can be tried again.
- **The schema checks the form, the Function checks the meaning.** The schema knows what an organisation number looks like. The Function knows whether its check digit is right.
- **Money is sent as text.** Converting it to a number failed on a computer with a decimal comma in its regional settings.
- **No Service Bus between the pipelines and the orchestration.** Direct calls are enough at this volume. At higher volume, a queue would take the place of the BizTalk MessageBox.

## What I would add in production

- A limit on the number of retries, and an alert when an invoice is stuck
- Key Vault and managed identities instead of passwords in app settings
- Tracked properties, to search for an invoice number across all runs
- Separate test and production environments, with an approval before each release

## The full design

This is the goal for version 3. Invoices above 10,000 SEK wait for a manager's digital signature, and smaller ones go straight to payment.

![Full design: after the ERP booking, invoices above 10,000 SEK wait for approval with a digital ID. Then the invoice is paid through the bank and the supplier gets a receipt. If the approval or the payment is refused, the ERP booking is undone.](docs/images/orchestration.png)
