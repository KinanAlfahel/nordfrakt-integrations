using System.Globalization;
using System.Xml.Linq;

namespace NordFrakt.InvoiceRules;

public record RuleError(string Rule, string Message);

/// <summary>
/// Checks the meaning of a standard invoice. The schema has already checked its form.
/// Every rule runs, so the supplier gets all errors at once.
/// </summary>
public static class InvoiceChecker
{
    private static readonly XNamespace Ns = "http://nordfrakt.se/schemas/standard-invoice/v1";
    private static readonly decimal[] SwedishVatRates = [25m, 12m, 6m, 0m];

    private sealed record Line(int Number, decimal Quantity, decimal UnitPrice, decimal VatRate, decimal LineTotal);

    public static IReadOnlyList<RuleError> Check(XDocument document)
    {
        XElement invoice = document.Element(Ns + "StandardInvoice")
            ?? throw new FormatException("The message is not a standard invoice.");

        XElement supplier = Child(invoice, "Supplier");
        XElement totals = Child(invoice, "Totals");
        string organisationNumber = Child(supplier, "OrganisationNumber").Value;
        string bankgiro = Child(supplier, "Bankgiro").Value;
        DateTime invoiceDate = (DateTime)Child(invoice, "InvoiceDate");
        DateTime dueDate = (DateTime)Child(invoice, "DueDate");
        decimal net = (decimal)Child(totals, "TotalExcludingVat");
        decimal vat = (decimal)Child(totals, "VatAmount");
        decimal toPay = (decimal)Child(totals, "TotalToPay");
        List<Line> lines = Child(invoice, "Lines").Elements(Ns + "Line").Select(ReadLine).ToList();

        var errors = new List<RuleError>();

        if (!HasValidCheckDigit(organisationNumber))
            errors.Add(new("organisation-number", $"The organisation number {organisationNumber} has a wrong check digit."));

        if (!HasValidCheckDigit(bankgiro))
            errors.Add(new("bankgiro", $"The bankgiro number {bankgiro} has a wrong check digit."));

        foreach (Line line in lines)
        {
            if (!SwedishVatRates.Contains(line.VatRate))
                errors.Add(new("vat-rate", $"Line {line.Number}: {Text(line.VatRate)} % is not a Swedish VAT rate."));

            decimal expected = Round(line.Quantity * line.UnitPrice);
            if (line.LineTotal != expected)
                errors.Add(new("line-total", $"Line {line.Number}: the total is {Money(line.LineTotal)}, but should be {Money(expected)}."));
        }

        decimal lineSum = lines.Sum(line => line.LineTotal);
        if (net != lineSum)
            errors.Add(new("net-total", $"The total without VAT is {Money(net)}, but the lines add up to {Money(lineSum)}."));

        // VAT is calculated per rate. A supplier may round every line instead,
        // so a difference of 0.01 per line is accepted.
        decimal expectedVat = lines
            .GroupBy(line => line.VatRate)
            .Sum(rate => Round(rate.Sum(line => line.LineTotal) * rate.Key / 100m));
        if (Math.Abs(vat - expectedVat) > 0.01m * lines.Count)
            errors.Add(new("vat-amount", $"The VAT is {Money(vat)}, but should be {Money(expectedVat)}."));

        if (toPay != net + vat)
            errors.Add(new("total-to-pay", $"The total to pay is {Money(toPay)}, but should be {Money(net + vat)}."));

        if (dueDate < invoiceDate)
            errors.Add(new("due-date", $"The due date {dueDate:yyyy-MM-dd} is before the invoice date {invoiceDate:yyyy-MM-dd}."));

        return errors;
    }

    /// <summary>The Luhn algorithm: used by both Swedish organisation numbers and bankgiro numbers.</summary>
    public static bool HasValidCheckDigit(string number)
    {
        int[] digits = number.Where(char.IsAsciiDigit).Select(c => c - '0').Reverse().ToArray();
        int sum = 0;
        for (int i = 0; i < digits.Length; i++)
        {
            int value = i % 2 == 1 ? digits[i] * 2 : digits[i];
            sum += value > 9 ? value - 9 : value;
        }
        return digits.Length > 0 && sum % 10 == 0;
    }

    private static Line ReadLine(XElement line, int index) => new(
        index + 1,
        (decimal)Child(line, "Quantity"),
        (decimal)Child(line, "UnitPrice"),
        (decimal)Child(line, "VatRate"),
        (decimal)Child(line, "LineTotal"));

    private static XElement Child(XElement parent, string name) =>
        parent.Element(Ns + name) ?? throw new FormatException($"{name} is missing.");

    private static decimal Round(decimal value) => Math.Round(value, 2, MidpointRounding.AwayFromZero);

    private static string Money(decimal value) => value.ToString("0.00", CultureInfo.InvariantCulture);

    private static string Text(decimal value) => value.ToString("0.##", CultureInfo.InvariantCulture);
}
