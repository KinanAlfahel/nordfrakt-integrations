using System.Xml;
using System.Xml.Linq;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;

namespace NordFrakt.InvoiceRules;

public record RulesResult(bool Approved, IReadOnlyList<RuleError> Errors);

public class InvoiceRulesFunction(ILogger<InvoiceRulesFunction> logger)
{
    /// <summary>
    /// Answers 200 for every readable invoice, also when rules fail: that is a business answer,
    /// not a technical error, so the Logic App must not retry it.
    /// </summary>
    [Function("invoice-rules")]
    public async Task<IActionResult> Run(
        [HttpTrigger(AuthorizationLevel.Function, "post")] HttpRequest request,
        CancellationToken cancellationToken)
    {
        try
        {
            XDocument invoice = await XDocument.LoadAsync(request.Body, LoadOptions.None, cancellationToken);
            IReadOnlyList<RuleError> errors = InvoiceChecker.Check(invoice);
            logger.LogInformation("Checked an invoice: {ErrorCount} errors", errors.Count);
            return new OkObjectResult(new RulesResult(errors.Count == 0, errors));
        }
        catch (Exception exception) when (exception is XmlException or FormatException)
        {
            return new BadRequestObjectResult(new { message = exception.Message });
        }
    }
}
