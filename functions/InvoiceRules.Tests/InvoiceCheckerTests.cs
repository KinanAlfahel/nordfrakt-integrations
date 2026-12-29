using System.Xml.Linq;
using NordFrakt.InvoiceRules;
using Xunit;

namespace InvoiceRules.Tests;

public class InvoiceCheckerTests
{
    private const string GoodInvoice = """
        <StandardInvoice xmlns="http://nordfrakt.se/schemas/standard-invoice/v1">
          <InvoiceNumber>A-1001</InvoiceNumber>
          <InvoiceDate>2027-01-04</InvoiceDate>
          <DueDate>2027-02-03</DueDate>
          <Currency>SEK</Currency>
          <Supplier>
            <SupplierId>supplier-a</SupplierId>
            <Name>Nordic Paper Test AB</Name>
            <OrganisationNumber>550199-0013</OrganisationNumber>
            <Bankgiro>0000-0018</Bankgiro>
          </Supplier>
          <Lines>
            <Line>
              <Description>Copy paper, box</Description>
              <Quantity>20</Quantity>
              <UnitPrice>400.00</UnitPrice>
              <VatRate>25</VatRate>
              <LineTotal>8000.00</LineTotal>
            </Line>
            <Line>
              <Description>Office coffee, 1 kg</Description>
              <Quantity>10</Quantity>
              <UnitPrice>200.00</UnitPrice>
              <VatRate>12</VatRate>
              <LineTotal>2000.00</LineTotal>
            </Line>
          </Lines>
          <Totals>
            <TotalExcludingVat>10000.00</TotalExcludingVat>
            <VatAmount>2240.00</VatAmount>
            <TotalToPay>12240.00</TotalToPay>
          </Totals>
        </StandardInvoice>
        """;

    private static string[] FailedRules(string invoice) =>
        InvoiceChecker.Check(XDocument.Parse(invoice)).Select(error => error.Rule).ToArray();

    [Fact]
    public void A_good_invoice_has_no_errors() => Assert.Empty(FailedRules(GoodInvoice));

    [Theory]
    [InlineData("550199-0013", "550199-0014", "organisation-number")]
    [InlineData("0000-0018", "0000-0019", "bankgiro")]
    [InlineData("<Quantity>20<", "<Quantity>21<", "line-total")]
    [InlineData(">10000.00<", ">10001.00<", "net-total,total-to-pay")]
    [InlineData(">2240.00<", ">2300.00<", "vat-amount,total-to-pay")]
    [InlineData(">12240.00<", ">12000.00<", "total-to-pay")]
    [InlineData("2027-02-03", "2027-01-03", "due-date")]
    [InlineData("<VatRate>12<", "<VatRate>20<", "vat-rate,vat-amount")]
    public void One_mistake_breaks_the_right_rules(string correct, string wrong, string expectedRules) =>
        Assert.Equal(expectedRules.Split(','), FailedRules(GoodInvoice.Replace(correct, wrong)));

    [Fact]
    public void All_errors_are_reported_at_once()
    {
        string invoice = GoodInvoice.Replace("550199-0013", "550199-0014").Replace("2027-02-03", "2027-01-03");

        Assert.Equal(["organisation-number", "due-date"], FailedRules(invoice));
    }

    [Fact]
    public void A_small_rounding_difference_in_the_VAT_is_accepted()
    {
        string invoice = GoodInvoice.Replace(">2240.00<", ">2240.02<").Replace(">12240.00<", ">12240.02<");

        Assert.Empty(FailedRules(invoice));
    }

    [Fact]
    public void Another_message_is_refused() =>
        Assert.Throws<FormatException>(() => InvoiceChecker.Check(XDocument.Parse("<Order />")));

    [Theory]
    [InlineData("550199-0013", true)]
    [InlineData("550198-0014", true)]
    [InlineData("550199-0031", false)]
    [InlineData("", false)]
    public void Check_digits(string number, bool expected) =>
        Assert.Equal(expected, InvoiceChecker.HasValidCheckDigit(number));
}
