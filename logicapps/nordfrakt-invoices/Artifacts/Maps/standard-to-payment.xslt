<?xml version="1.0" encoding="utf-8"?>
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns:s="http://nordfrakt.se/schemas/standard-invoice/v1"
                xmlns="urn:iso:std:iso:20022:tech:xsd:pain.001.001.03"
                exclude-result-prefixes="s">
  <xsl:output method="xml" encoding="utf-8" indent="yes" />

  <!-- Input: <PaymentRequest bookingId="" created=""> around the standard invoice.
       The booking number is the reference that the bank sends back. -->
  <xsl:template match="/PaymentRequest">
    <xsl:variable name="invoice" select="s:StandardInvoice" />
    <Document>
      <CstmrCdtTrfInitn>
        <GrpHdr>
          <MsgId><xsl:value-of select="@bookingId" /></MsgId>
          <CreDtTm><xsl:value-of select="@created" /></CreDtTm>
          <NbOfTxs>1</NbOfTxs>
          <CtrlSum><xsl:value-of select="$invoice/s:Totals/s:TotalToPay" /></CtrlSum>
          <InitgPty><Nm>NordFrakt AB</Nm></InitgPty>
        </GrpHdr>
        <PmtInf>
          <PmtInfId><xsl:value-of select="@bookingId" /></PmtInfId>
          <PmtMtd>TRF</PmtMtd>
          <ReqdExctnDt><xsl:value-of select="$invoice/s:DueDate" /></ReqdExctnDt>
          <Dbtr><Nm>NordFrakt AB</Nm></Dbtr>
          <!-- Made-up account and bank -->
          <DbtrAcct>
            <xsl:call-template name="Bankgiro"><xsl:with-param name="number" select="'0000-0034'" /></xsl:call-template>
          </DbtrAcct>
          <DbtrAgt><FinInstnId><BIC>TESTSESS</BIC></FinInstnId></DbtrAgt>
          <CdtTrfTxInf>
            <PmtId><EndToEndId><xsl:value-of select="@bookingId" /></EndToEndId></PmtId>
            <Amt>
              <InstdAmt Ccy="{$invoice/s:Currency}"><xsl:value-of select="$invoice/s:Totals/s:TotalToPay" /></InstdAmt>
            </Amt>
            <Cdtr><Nm><xsl:value-of select="substring($invoice/s:Supplier/s:Name, 1, 140)" /></Nm></Cdtr>
            <CdtrAcct>
              <xsl:call-template name="Bankgiro"><xsl:with-param name="number" select="$invoice/s:Supplier/s:Bankgiro" /></xsl:call-template>
            </CdtrAcct>
            <RmtInf><Ustrd><xsl:value-of select="substring($invoice/s:InvoiceNumber, 1, 140)" /></Ustrd></RmtInf>
          </CdtTrfTxInf>
        </PmtInf>
      </CstmrCdtTrfInitn>
    </Document>
  </xsl:template>

  <!-- 0000-0018 becomes 00000018. BGNR means that the number is a bankgiro -->
  <xsl:template name="Bankgiro">
    <xsl:param name="number" />
    <Id>
      <Othr>
        <Id><xsl:value-of select="translate($number, '-', '')" /></Id>
        <SchmeNm><Prtry>BGNR</Prtry></SchmeNm>
      </Othr>
    </Id>
  </xsl:template>
</xsl:stylesheet>