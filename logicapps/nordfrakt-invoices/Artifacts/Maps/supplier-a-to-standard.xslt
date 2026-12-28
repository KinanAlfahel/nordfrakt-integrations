<?xml version="1.0" encoding="utf-8"?>
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns:a="http://nordic-paper.test/invoice"
                xmlns="http://nordfrakt.se/schemas/standard-invoice/v1"
                exclude-result-prefixes="a">
  <xsl:output method="xml" encoding="utf-8" indent="yes" />

  <xsl:template match="/a:PaperInvoice">
    <StandardInvoice>
      <InvoiceNumber><xsl:value-of select="@number" /></InvoiceNumber>
      <InvoiceDate><xsl:value-of select="a:Issued" /></InvoiceDate>
      <DueDate><xsl:value-of select="a:PayBefore" /></DueDate>
      <Currency>SEK</Currency>
      <xsl:apply-templates select="a:Seller" />
      <Lines>
        <xsl:apply-templates select="a:Rows/a:Row" />
      </Lines>
      <Totals>
        <TotalExcludingVat><xsl:value-of select="a:Sum/@net" /></TotalExcludingVat>
        <VatAmount><xsl:value-of select="a:Sum/@vat" /></VatAmount>
        <TotalToPay><xsl:value-of select="a:Sum/@gross" /></TotalToPay>
      </Totals>
    </StandardInvoice>
  </xsl:template>

  <!-- 5501990013 becomes 550199-0013, and 00000018 becomes 0000-0018 -->
  <xsl:template match="a:Seller">
    <Supplier>
      <SupplierId>supplier-a</SupplierId>
      <Name><xsl:value-of select="a:CompanyName" /></Name>
      <OrganisationNumber>
        <xsl:value-of select="concat(substring(a:OrgNr, 1, 6), '-', substring(a:OrgNr, 7))" />
      </OrganisationNumber>
      <Bankgiro>
        <xsl:value-of select="concat(substring(a:BankgiroNr, 1, string-length(a:BankgiroNr) - 4), '-', substring(a:BankgiroNr, string-length(a:BankgiroNr) - 3))" />
      </Bankgiro>
    </Supplier>
  </xsl:template>

  <xsl:template match="a:Row">
    <Line>
      <Description><xsl:value-of select="@text" /></Description>
      <Quantity><xsl:value-of select="@qty" /></Quantity>
      <UnitPrice><xsl:value-of select="@price" /></UnitPrice>
      <VatRate><xsl:value-of select="@vat" /></VatRate>
      <LineTotal><xsl:value-of select="@amount" /></LineTotal>
    </Line>
  </xsl:template>
</xsl:stylesheet>