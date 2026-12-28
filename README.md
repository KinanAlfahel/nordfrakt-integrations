# NordFrakt integrations

Classic BizTalk integration patterns rebuilt on Azure Logic Apps Standard.

NordFrakt is a fictional Swedish logistics company. Its suppliers send invoices in different formats. One orchestration takes each invoice from the supplier's file all the way to payment, across five systems. Every outside system is simulated and runs locally in Docker, so the project costs nothing to run.

> **Status:** in progress. The design is done, and the main Logic Apps building blocks are tested locally: SFTP trigger, XML validation, XSLT map and flat file decoding. Version 1 is being built, and the sections below describe the full design.

| Version | What it adds | Status |
|---|---|---|
| 1 | Receive pipelines, business checks, ERP booking | In progress |
| 2 | Digital ID approval, with undo of the ERP booking | Planned |
| 3 | Bank payment and supplier receipt | Planned |

## The orchestration

Invoices above 10,000 SEK wait for a manager's digital signature. Smaller ones go straight to payment.

![Orchestration: a supplier invoice is received, checked, booked in the ERP, approved with a digital ID if it is above 10,000 SEK, paid through the bank and archived. If a step fails, the invoice goes to an error or retry folder, or the ERP booking is undone.](docs/images/orchestration.png)

## The receive pipelines

Each supplier has its own pipeline, built as a small workflow. Both end in the same standard invoice, so the orchestration never needs to know which supplier sent it. If one invoice in supplier B's file is bad, only that one goes to the error folder.

![Receive pipelines: supplier A's XML and supplier B's flat file are each validated and mapped to the same standard invoice. Supplier B's file is first decoded and split into single invoices.](docs/images/receive-pipelines.png)

## From commit to release

![From commit to release: a feature branch runs in dev, a merge to main runs in test, and production is locked behind an approval.](docs/images/ci-cd.png)

This part is planned and not built yet. Dev and test will run in GitHub Actions on temporary machines. Production will be prepared but not deployed.

## BizTalk to Azure

| BizTalk | In this project |
|---|---|
| SFTP receive location | Logic Apps built-in SFTP trigger |
| XML disassembler and validator | XML Validation action with an XSD |
| Flat file disassembler | Flat File Decoding action |
| Debatching | Split into one run per invoice |
| BizTalk map | Transform XML action with an XSLT map |
| Business Rules Engine | Azure Function in C# |
| Correlation set | Workflow that pauses until its callback arrives |
| Compensating transaction | Steps that undo the ERP booking |
| Suspended messages | Error and retry folders, run history, resubmit |
| BAM tracking | Tracked properties: supplier and invoice number |
| Binding files and SSO configuration | Parameters per environment, and app settings |

## Design decisions

- **No Service Bus between the pipelines and the orchestration.** Direct calls are enough at this volume. At higher volume, a queue would take the place of the BizTalk MessageBox.
- **Simulated bank and digital ID.** Anyone can clone the project and run it without accounts, certificates or cost.
