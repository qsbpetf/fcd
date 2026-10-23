/**
 * Created by peterfriberg on 2024-10-16.
 */

@IsTest
private class PpcOpportunityProductMapperTest {

    static void setup() {
        // create default product
        String defaultProductName;
        Map<String, PpcProductToSalesforceMapping__mdt> rows = PpcProductToSalesforceMapping__mdt.getAll();
        for (PpcProductToSalesforceMapping__mdt row : rows.values()) {
            String prodName = row.ProductName__c;
            String salesforceProduct = row.SalesforceProductName__c;
            if (prodName == null) {
                defaultProductName = salesforceProduct;
                break;
            }
        }

        Product2 prod = TestDataFactory.getProduct();
        System.debug(prod);
        prod.Name = defaultProductName;
        insert prod;

        PricebookEntry pbe = TestDataFactory.getPbEntry(Test.getStandardPricebookId(), prod.Id, 'EUR');
        insert pbe;
    }

    @IsTest
    static void getInstanceSuccessfully() {
        PpcOpportunityProductMapper instance = PpcOpportunityProductMapper.getInstance();
        System.assertNotEquals(null, instance);
    }

    @IsTest
    static void testMapProductsFromQuoteSuccessful() {
        setup();

        PpcOpportunityProductMapper instance = PpcOpportunityProductMapper.getInstance();
        PortalCommerceApiQuotes.QuoteInfo quoteInfo = new PortalCommerceApiQuotes.QuoteInfo();
        quoteInfo.quoteNumber = '123';
        quoteInfo.upcomingBills = new PortalCommerceApiQuotes.BillItem();
        quoteInfo.upcomingBills.lines = new List<PortalCommerceApiQuotes.BillLineItem>();
        quoteInfo.upcomingBills.lines.add(new PortalCommerceApiQuotes.BillLineItem());
        quoteInfo.upcomingBills.lines[0].description = 'Use default product';
        quoteInfo.upcomingBills.lines[0].quantity = 50;
        quoteInfo.upcomingBills.lines[0].total = 100;
        quoteInfo.upcomingBills.lines[0].subTotal = 50;
        quoteInfo.upcomingBills.lines.add(new PortalCommerceApiQuotes.BillLineItem());
        quoteInfo.upcomingBills.lines[1].description = 'Use default product';
        quoteInfo.upcomingBills.lines[1].quantity = 40;
        quoteInfo.upcomingBills.lines[1].total = -20;
        quoteInfo.upcomingBills.lines[1].subTotal = -10;

        Account acc = TestDataFactory.getAccount('Finland', 'EUR');
        insert acc;

        Opportunity opp = TestDataFactory.getOpp(acc.Id, 'EUR');
        opp.Pricebook2Id = Test.getStandardPricebookId();
        insert opp;

        Double conversionFactor = 1.0;
        OpportunityProductMapper.LogData logData = new OpportunityProductMapper.LogData();

        Test.startTest();
        List<OpportunityLineItem> opportunityLineItemsAll = instance.mapProducts(quoteInfo, opp, conversionFactor, logData, false);
        List<OpportunityLineItem> opportunityLineItemsMerged = instance.mapProducts(quoteInfo, opp, conversionFactor, logData, true);
        Test.stopTest();

        System.assertEquals(2, opportunityLineItemsAll.size());
        System.assertEquals(1, opportunityLineItemsMerged.size());
    }

    @IsTest
    static void testMapProductsFromQuoteMonthlyToAnnualUpgradeKeepsAnnualLabel() {
        setup();

        PPC_InvoiceAutoImportSettings__c settings = PPC_InvoiceAutoImportSettings__c.getOrgDefaults();
        settings.MergeDateRanges__c = true;
        upsert settings;

        PpcOpportunityProductMapper instance = PpcOpportunityProductMapper.getInstance();

        PortalCommerceApiQuotes.QuoteInfo quoteInfo = new PortalCommerceApiQuotes.QuoteInfo();
        quoteInfo.quoteNumber = 'QT-TEST-001';
        quoteInfo.upcomingBills = new PortalCommerceApiQuotes.BillItem();
        quoteInfo.upcomingBills.lines = new List<PortalCommerceApiQuotes.BillLineItem>();

        // Short Monthly proration row created by a mid-term upgrade - appears FIRST,
        // same order as in the real Atlassian API response.
        PortalCommerceApiQuotes.BillLineItem monthlyLine = new PortalCommerceApiQuotes.BillLineItem();
        monthlyLine.description = 'Unmapped Test Product, Monthly, Standard (USD, Default)';
        monthlyLine.entSlug = 'E-TEST-0001';
        monthlyLine.quantity = 200;
        monthlyLine.subTotal = 26308;
        monthlyLine.period = new PortalCommerceApiQuotes.PeriodType();
        monthlyLine.period.startsAt = Datetime.newInstanceGmt(2026, 10, 15).getTime();
        monthlyLine.period.endsAt = Datetime.newInstanceGmt(2026, 10, 24).getTime(); // 9 days
        quoteInfo.upcomingBills.lines.add(monthlyLine);

        // Full Annual period row for the same entitlement - appears AFTER the proration.
        PortalCommerceApiQuotes.BillLineItem annualLine = new PortalCommerceApiQuotes.BillLineItem();
        annualLine.description = 'Unmapped Test Product, Annual, Standard (USD, Default)';
        annualLine.entSlug = 'E-TEST-0001';
        annualLine.quantity = 200;
        annualLine.subTotal = 1172307;
        annualLine.period = new PortalCommerceApiQuotes.PeriodType();
        annualLine.period.startsAt = Datetime.newInstanceGmt(2026, 10, 24).getTime();
        annualLine.period.endsAt = Datetime.newInstanceGmt(2027, 10, 15).getTime(); // 356 days
        quoteInfo.upcomingBills.lines.add(annualLine);

        Account acc = TestDataFactory.getAccount('Finland', 'EUR');
        insert acc;

        Opportunity opp = TestDataFactory.getOpp(acc.Id, 'EUR');
        opp.Pricebook2Id = Test.getStandardPricebookId();
        insert opp;

        Double conversionFactor = 1.0;
        OpportunityProductMapper.LogData logData = new OpportunityProductMapper.LogData();

        Test.startTest();
        List<OpportunityLineItem> merged = instance.mapProducts(quoteInfo, opp, conversionFactor, logData, true);
        Test.stopTest();

        System.assertEquals(1, merged.size(), 'Monthly and Annual sub-periods of the same entitlement should merge into a single line item');
        System.assertEquals('Unmapped Test Product, Annual, Standard (USD, Default)', merged[0].Additional_Info__c,
            'The merged line item should be labelled after the dominant (Annual) period, not the short Monthly proration');
        System.assertEquals(Date.newInstance(2026, 10, 15), merged[0].License_Start_date__c);
        System.assertEquals(Date.newInstance(2027, 10, 15), merged[0].License_end_date__c);
    }

    @IsTest
    static void testMapProductsFromInvoiceSuccessful() {
        setup();

        PpcOpportunityProductMapper instance = PpcOpportunityProductMapper.getInstance();
        PortalCommerceApiInvoices.InvoiceInfo invoiceInfo = new PortalCommerceApiInvoices.InvoiceInfo();
        invoiceInfo.invoiceNumber = '123';
        invoiceInfo.items = new List<PortalCommerceApiInvoices.InvoiceItem>();
        invoiceInfo.items.add(new PortalCommerceApiInvoices.InvoiceItem());
        invoiceInfo.items[0].description = 'Use default product';
        invoiceInfo.items[0].quantity = 50;
        invoiceInfo.items[0].total = 100;
        invoiceInfo.items[0].subTotal = 50;
        invoiceInfo.items.add(new PortalCommerceApiInvoices.InvoiceItem());
        invoiceInfo.items[1].description = 'Use default product';
        invoiceInfo.items[1].quantity = 40;
        invoiceInfo.items[1].total = -20;
        invoiceInfo.items[1].subTotal = -10;

        Account acc = TestDataFactory.getAccount('Finland', 'EUR');
        insert acc;

        Opportunity opp = TestDataFactory.getOpp(acc.Id, 'EUR');
        opp.Pricebook2Id = Test.getStandardPricebookId();
        insert opp;

        Double conversionFactor = 1.0;
        OpportunityProductMapper.LogData logData = new OpportunityProductMapper.LogData();

        Test.startTest();
        List<OpportunityLineItem> opportunityLineItemsAll = instance.mapProducts(invoiceInfo, opp, conversionFactor, logData, false);
        List<OpportunityLineItem> opportunityLineItemsMerged = instance.mapProducts(invoiceInfo, opp, conversionFactor, logData, true);
        Test.stopTest();

        System.assertEquals(2, opportunityLineItemsAll.size());
        System.assertEquals(1, opportunityLineItemsMerged.size());
    }
}