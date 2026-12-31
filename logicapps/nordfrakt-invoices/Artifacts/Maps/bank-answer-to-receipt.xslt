<?xml version="1.0" encoding="utf-8"?>
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns:b="urn:iso:std:iso:20022:tech:xsd:pain.002.001.03"
                xmlns="http://nordfrakt.se/schemas/payment-receipt/v1"
                exclude-result-prefixes="b">
  <xsl:output method="xml" encoding="utf-8" indent="yes" />

  <xsl:template match="/">
    <xsl:apply-templates select="//b:TxInfAndSts" />
  </xsl:template>

  <!-- One payment per file, so one receipt -->
  <xsl:template match="b:TxInfAndSts">
    <PaymentReceipt>
      <InvoiceNumber><xsl:value-of select="b:OrgnlTxRef/b:RmtInf/b:Ustrd" /></InvoiceNumber>
      <Supplier><xsl:value-of select="b:OrgnlTxRef/b:Cdtr/b:Nm" /></Supplier>
      <PaymentDate><xsl:value-of select="b:OrgnlTxRef/b:ReqdExctnDt" /></PaymentDate>
      <Amount currency="{b:OrgnlTxRef/b:Amt/b:InstdAmt/@Ccy}"><xsl:value-of select="b:OrgnlTxRef/b:Amt/b:InstdAmt" /></Amount>
      <Reference><xsl:value-of select="b:OrgnlEndToEndId" /></Reference>
    </PaymentReceipt>
  </xsl:template>
</xsl:stylesheet>