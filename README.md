# NordFrakt integrations

Classic BizTalk integration patterns rebuilt on Azure Logic Apps Standard.

[![Tests](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/tests.yml/badge.svg)](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/tests.yml)
[![Logic App test](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/logic-app-test.yml/badge.svg)](https://github.com/KinanAlfahel/nordfrakt-integrations/actions/workflows/logic-app-test.yml)

I built this personal project to show how classic BizTalk integration patterns work on Azure Logic Apps Standard.

NordFrakt is a fictional Swedish logistics company. Two suppliers send invoices in completely different formats: one sends XML, the other a flat file with many invoices. The integration checks every invoice, translates it to one standard format and books it in the ERP. Invoices above 10,000 SEK also need a manager's approval, and if the manager says no, the booking is cancelled. Then the invoice is paid through the bank, and the supplier gets a receipt. Invalid invoices get an error report, and if a system is down, the invoice is tried again automatically.

All outside systems are simulated, so anyone can run the project on their own computer at no cost.

| Version | What it adds | Status |
|---|---|---|
| 1 | Receive pipelines, business rules, ERP booking, error handling and retries | Done |
| 2 | Manager approval with a simulated digital ID, and undo of the ERP booking | Done |
| 3 | Bank payment (ISO 20022) and a receipt to the supplier | Done |

## How it works

![From invoice file to payment: an invoice file goes through a receive pipeline, a check of the business rules, a check in the company register and a booking in the ERP. Invoices above 10,000 SEK wait for a manager to approve them with a simulated digital ID. The others go straight to payment. The bank gets a payment file and answers, and the supplier gets a receipt. If the manager or the bank says no, the booking is undone and a report is written. Invoices that are not valid, break a rule or come from a company that is not active also get a report. If a system is down, the invoice waits in the retry folder.](docs/images/version-3.png)

There are seven workflows:

| Workflow | What it does |
|---|---|
| `receive-supplier-a` | Picks up an XML file, validates it and maps it to the standard invoice |
| `receive-supplier-b` | Decodes a flat file, splits it into single invoices and maps each one |
| `process-invoice` | The main orchestration: business rules, company register, ERP |
| `approve-invoice` | Waits for the manager's answer. Then it starts the payment, or cancels the ERP booking |
| `pay-invoice` | Maps the invoice to a payment file (`pain.001`) and sends it to the bank |
| `receive-bank-answer` | Reads the bank's answer (`pain.002`). Then it sends the receipt, or cancels the ERP booking |
| `retry-invoices` | Every 2 minutes, tries the invoices that failed because a system was down |

### The receive pipelines

![Receive pipelines: supplier A's XML is validated, mapped to the standard invoice and validated again. Supplier B's flat file is decoded, split into single invoices, mapped and validated. Both continue to the main orchestration.](docs/images/receive-pipelines.png)

Both pipelines end in the same standard invoice, so the orchestration never needs to know which supplier sent it. A new supplier needs its own schema, map and pipeline, but the orchestration, the rules and the ERP stay the same.

### Schemas

| Schema | Describes | Used in |
|---|---|---|
| `supplier-a-invoice.xsd` | Supplier A's XML invoice | `receive-supplier-a` |
| `supplier-b-flatfile.xsd` | Supplier B's flat file, with flat file annotations | `receive-supplier-b` |
| `standard-invoice.xsd` | The standard invoice that both suppliers are mapped to | Both receive workflows |
| `bank-payment.xsd` | The payment file to the bank: the part of `pain.001.001.03` that is used here | `pay-invoice` |
| `bank-answer.xsd` | The bank's answer: the part of `pain.002.001.03` that is used here | `receive-bank-answer` |
| `payment-receipt.xsd` | The receipt to the supplier | `receive-bank-answer` |

### Maps

| Map | From | To | Used in |
|---|---|---|---|
| `supplier-a-to-standard.xslt` | Supplier A's XML | Standard invoice | `receive-supplier-a` |
| `supplier-b-to-standard.xslt` | Supplier B's decoded flat file | Standard invoice | `receive-supplier-b` |
| `standard-to-payment.xslt` | Standard invoice and booking number | Payment file | `pay-invoice` |
| `bank-answer-to-receipt.xslt` | The bank's answer | Receipt | `receive-bank-answer` |

### The approval

After an invoice above 10,000 SEK is booked, `process-invoice` starts `approve-invoice`. That workflow sends the invoice to the approvals page and pauses until a manager approves or rejects it, for up to two days.

- **Approved:** the booking stays, and the payment starts.
- **Rejected or no answer:** the booking is cancelled in the ERP, and `/error` gets a report that says who decided.

The digital ID is simulated: the manager picks a name from a list. A real one would prove who is signing.

### The payment

`pay-invoice` puts a payment file in the bank's SFTP folder. The simulated bank answers with another file, which `receive-bank-answer` picks up:

- **Paid:** the supplier gets a receipt in `/outbound`.
- **Refused:** the booking is cancelled in the ERP, and `/error` gets a report with the bank's reason.

The ERP's booking number goes along as the payment reference, and the bank sends it back in its answer. That is how the answer finds its invoice, so no workflow has to stay open and wait for the bank.

### When something goes wrong

| What happened | Result |
|---|---|
| The file or the invoice is not valid | Report in `/error` |
| The invoice breaks a business rule, or the company is not active | Report in `/error` with **all** the reasons |
| One invoice in supplier B's file is bad | Report for that invoice. The others are booked |
| A system is down | The orchestration tries 5 times. Then the invoice waits in `/retry` until the system is back |
| The manager rejects the invoice, or does not answer in two days | The ERP booking is cancelled. Report in `/error` |
| The bank refuses the payment | The ERP booking is cancelled. Report in `/error` |
| The approval cannot be started | The ERP booking is cancelled, and the invoice waits in `/retry` |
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
| Map with more than one input message | The invoice and the booking number are put in one XML message before the map |
| Debatching, recoverable interchange | For each with its own error handling per invoice |
| BizTalk map | Transform XML action with an XSLT map |
| Business Rules Engine | Azure Function in C# with unit tests |
| Call Orchestration | A workflow that calls another workflow |
| Scope with exception handler | Scope with "run after" steps |
| Suspended messages | `/error` with a report, `/retry` with automatic retries |
| Binding file and SSO configuration | `connections.json`, `parameters.json` and app settings |
| Correlation set | HTTP Webhook action: `approve-invoice` waits, and the answer finds the right run. For the bank, the booking number in the files |
| Compensating transaction | The ERP booking is cancelled if the approval is rejected, not answered or cannot be started, or if the bank refuses the payment |

## Technology

Azure Logic Apps Standard · Azure Functions (C#, .NET 10) · XSD and XSLT · ISO 20022 · Python and FastAPI · Docker Compose · SFTP · GitHub Actions · xUnit and pytest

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

Invoices above 10,000 SEK wait for you at http://localhost:8020, where you can approve or reject them.

You can look in the ERP at http://localhost:8010/docs and in the company register at http://localhost:8011/docs.

## Automatic tests

![GitHub Actions: every push runs the C# and Python tests. A push to main also starts the real Logic App, approves one invoice and rejects another. A release step is planned.](docs/images/ci-cd.png)

GitHub Actions starts the real Logic App on a Windows machine. It approves one invoice and rejects another, and checks in the ERP that the first is still booked and the second is cancelled. There is no SFTP server on that machine. The test therefore stops when the payment file is valid, and the tests with supplier files run locally for now.

## Design decisions

- **A standard invoice in the middle.** Direct maps would be simpler with one receiver, but the rules, the ERP and the bank payment all read the same format.
- **"Rejected" and "failed" are different.** Rejected means the supplier must correct the invoice. Failed means a system had a problem, so the same invoice can be tried again.
- **The schema checks the form, the Function checks the meaning.** The schema knows what an organisation number looks like. The Function knows whether its check digit is right.
- **Money is sent as text.** Converting it to a number failed on a computer with a decimal comma in its regional settings.
- **No Service Bus between the pipelines and the orchestration.** Direct calls are enough at this volume. At higher volume, a queue would take the place of the BizTalk MessageBox.

## What I would add in production

- A limit on the number of retries, and an alert when an invoice is stuck or a booking could not be cancelled
- Payment files and answers that are signed and encrypted
- A real digital ID, and approvals saved in a database. Now the page forgets them when it restarts
- Key Vault and managed identities instead of passwords in app settings
- Tracked properties, to search for an invoice number across all runs
- Separate test and production environments, with an approval before each release
