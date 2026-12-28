<?xml version="1.0" encoding="utf-8"?>
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns:in="http://nordfrakt.se/test/invoice"
                xmlns="http://nordfrakt.se/standard/invoice"
                exclude-result-prefixes="in">
  <xsl:output method="xml" encoding="utf-8" indent="yes" />

  <xsl:template match="/in:Invoice">
    <StandardInvoice>
      <Id><xsl:value-of select="in:InvoiceNumber" /></Id>
      <SupplierName><xsl:value-of select="in:Supplier" /></SupplierName>
      <TotalAmount currency="SEK"><xsl:value-of select="in:Amount" /></TotalAmount>
      <NeedsApproval><xsl:value-of select="in:Amount &gt; 10000" /></NeedsApproval>
    </StandardInvoice>
  </xsl:template>
</xsl:stylesheet>