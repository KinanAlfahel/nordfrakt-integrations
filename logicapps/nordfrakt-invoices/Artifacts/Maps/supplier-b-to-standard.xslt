<?xml version="1.0" encoding="utf-8"?>
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns="http://nordfrakt.se/schemas/standard-invoice/v1">
  <xsl:output method="xml" encoding="utf-8" indent="yes" />

  <xsl:template match="/Invoice">
    <StandardInvoice>
      <InvoiceNumber><xsl:value-of select="Header/InvoiceNumber" /></InvoiceNumber>
      <InvoiceDate><xsl:value-of select="Header/InvoiceDate" /></InvoiceDate>
      <DueDate><xsl:value-of select="Header/DueDate" /></DueDate>
      <Currency>SEK</Currency>
      <xsl:apply-templates select="Header" />
      <Lines>
        <xsl:apply-templates select="Line" />
      </Lines>
      <Totals>
        <TotalExcludingVat><xsl:value-of select="Total/Net" /></TotalExcludingVat>
        <VatAmount><xsl:value-of select="Total/Vat" /></VatAmount>
        <TotalToPay><xsl:value-of select="Total/Gross" /></TotalToPay>
      </Totals>
    </StandardInvoice>
  </xsl:template>

  <xsl:template match="Header">
    <Supplier>
      <SupplierId>supplier-b</SupplierId>
      <Name><xsl:value-of select="SupplierName" /></Name>
      <OrganisationNumber>
        <xsl:value-of select="concat(substring(OrgNumber, 1, 6), '-', substring(OrgNumber, 7))" />
      </OrganisationNumber>
      <Bankgiro>
        <xsl:value-of select="concat(substring(Bankgiro, 1, string-length(Bankgiro) - 4), '-', substring(Bankgiro, string-length(Bankgiro) - 3))" />
      </Bankgiro>
    </Supplier>
  </xsl:template>

  <xsl:template match="Line">
    <Line>
      <Description><xsl:value-of select="Description" /></Description>
      <Quantity><xsl:value-of select="Quantity" /></Quantity>
      <UnitPrice><xsl:value-of select="UnitPrice" /></UnitPrice>
      <VatRate><xsl:value-of select="VatRate" /></VatRate>
      <LineTotal><xsl:value-of select="LineTotal" /></LineTotal>
    </Line>
  </xsl:template>
</xsl:stylesheet>