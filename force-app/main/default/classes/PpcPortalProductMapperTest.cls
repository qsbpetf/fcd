/**
 * Matching rules for Commerce API quote and invoice descriptions.
 * The rows are supplied to the mapper, so the test does not depend on org metadata.
 */
@IsTest
private class PpcPortalProductMapperTest {

    @IsTest
    static void cloudDescriptionMatchesRowAfterCurrencySuffixIsRemoved() {
        PpcPortalProductMapper mapper = mapperWithStandardRows();

        PortalProductMapper.MappingResult result = mapper.mapProduct(
            'Jira, Premium, Annual (USD, Default, 29-03-2024)'
        );

        System.assertEquals(true, result.found);
        System.assertEquals('Atlassian Cloud - Premium - Jira Software', result.product.Name);
        System.assertEquals('Jira, Premium, Annual', result.portalProduct);
    }

    @IsTest
    static void dataCenterCoreDescriptionKeepsParenthesisInsideTheName() {
        PpcPortalProductMapper mapper = mapperWithStandardRows();

        PortalProductMapper.MappingResult jira = mapper.mapProduct(
            'Jira (Data Center) Annual (USD, Default, 17-02-2026)'
        );
        PortalProductMapper.MappingResult confluence = mapper.mapProduct(
            'Confluence (Data Center) Annual (USD, Default, 17-02-2026)'
        );

        System.assertEquals('Atlassian Data Center - Jira Software', jira.product.Name);
        System.assertEquals('Jira (Data Center) Annual', jira.portalProduct);
        System.assertEquals('Atlassian Data Center - Confluence', confluence.product.Name);
        System.assertEquals('Confluence (Data Center) Annual', confluence.portalProduct);
    }

    @IsTest
    static void unmatchedDataCenterMarketplaceUsesDataCenterDefault() {
        PpcPortalProductMapper mapper = mapperWithStandardRows();

        PortalProductMapper.MappingResult scriptRunner = mapper.mapProduct(
            'ScriptRunner for Jira Data Center ANNUAL USD COMMERCIAL DATACENTER'
        );
        PortalProductMapper.MappingResult jmwe = mapper.mapProduct(
            'Jira Misc Workflow Extensions (JMWE) Data Center ANNUAL USD COMMERCIAL DATACENTER'
        );

        System.assertEquals(true, scriptRunner.found);
        System.assertEquals('Atlassian Data Center - Marketplace Application', scriptRunner.product.Name);
        System.assertEquals('Atlassian Data Center - Marketplace Application', jmwe.product.Name);
        System.assertEquals(
            'Jira Misc Workflow Extensions (JMWE) Data Center ANNUAL USD COMMERCIAL DATACENTER',
            jmwe.portalProduct
        );
    }

    @IsTest
    static void unmatchedCloudDescriptionKeepsCloudDefault() {
        PpcPortalProductMapper mapper = mapperWithStandardRows();

        PortalProductMapper.MappingResult result = mapper.mapProduct(
            'Guard, Mystery, Annual (USD, Default, 01-01-2026)'
        );

        System.assertEquals(true, result.found);
        System.assertEquals('Atlassian Cloud - Marketplace Application', result.product.Name);
    }

    @IsTest
    static void fullDescriptionWinsOverTheShorterKey() {
        PpcPortalProductMapper mapper = mapperWithStandardRows();

        PortalProductMapper.MappingResult result = mapper.mapProduct(
            'Confluence, Standard, Annual (USD, Default, 13-10-2026)'
        );

        System.assertEquals('Atlassian Cloud - Standard - Confluence (exact description)', result.product.Name);
    }

    @IsTest
    static void parenthesisThatIsNotACurrencySuffixStaysInTheKey() {
        PpcPortalProductMapper mapper = mapperWithStandardRows();

        PortalProductMapper.MappingResult result = mapper.mapProduct(
            'Jira Premium annual SOCIAL_IMPACT (0-25 100.0% off, remaining 75.0% off) USD'
        );

        System.assertEquals('Atlassian Cloud - Premium - Jira Software (social impact)', result.product.Name);
    }

    @IsTest
    static void duplicateProductNameIsNotMapped() {
        List<PpcPortalProductMapper.ProductInfo> infos = standardInfos();
        infos.add(new PpcPortalProductMapper.ProductInfo(
            'Jira, Premium, Monthly',
            'Atlassian Cloud - Premium - Jira Software'
        ));
        infos.add(new PpcPortalProductMapper.ProductInfo(
            'Jira, Premium, Monthly',
            'Atlassian Cloud - Premium - Jira Software'
        ));
        PpcPortalProductMapper mapper = new PpcPortalProductMapper(infos, productsByName());

        PortalProductMapper.MappingResult result = mapper.mapProduct(
            'Jira, Premium, Monthly (USD, Default, 29-03-2024)'
        );

        System.assertEquals(false, result.found);
        System.assertEquals(null, result.product);
    }

    @IsTest
    static void missingDataCenterDefaultFallsBackToCloudDefault() {
        List<PpcPortalProductMapper.ProductInfo> infos = new List<PpcPortalProductMapper.ProductInfo>{
            new PpcPortalProductMapper.ProductInfo(null, 'Atlassian Cloud - Marketplace Application')
        };
        PpcPortalProductMapper mapper = new PpcPortalProductMapper(infos, productsByName());

        PortalProductMapper.MappingResult result = mapper.mapProduct(
            'ScriptRunner for Jira Data Center ANNUAL USD COMMERCIAL DATACENTER'
        );

        System.assertEquals('Atlassian Cloud - Marketplace Application', result.product.Name);
    }

    private static PpcPortalProductMapper mapperWithStandardRows() {
        return new PpcPortalProductMapper(standardInfos(), productsByName());
    }

    private static List<PpcPortalProductMapper.ProductInfo> standardInfos() {
        return new List<PpcPortalProductMapper.ProductInfo>{
            new PpcPortalProductMapper.ProductInfo(null, 'Atlassian Cloud - Marketplace Application'),
            new PpcPortalProductMapper.ProductInfo(
                PpcPortalProductMapper.DATA_CENTER_DEFAULT_KEY,
                'Atlassian Data Center - Marketplace Application'
            ),
            new PpcPortalProductMapper.ProductInfo('Jira', 'Atlassian Cloud - Premium - Jira Software'),
            new PpcPortalProductMapper.ProductInfo('Confluence', 'Atlassian Cloud - Premium - Confluence'),
            new PpcPortalProductMapper.ProductInfo('Jira, Premium, Annual', 'Atlassian Cloud - Premium - Jira Software'),
            new PpcPortalProductMapper.ProductInfo('Jira (Data Center) Annual', 'Atlassian Data Center - Jira Software'),
            new PpcPortalProductMapper.ProductInfo('Confluence (Data Center) Annual', 'Atlassian Data Center - Confluence'),
            new PpcPortalProductMapper.ProductInfo(
                'Confluence, Standard, Annual',
                'Atlassian Cloud - Standard - Confluence'
            ),
            new PpcPortalProductMapper.ProductInfo(
                'Confluence, Standard, Annual (USD, Default, 13-10-2026)',
                'Atlassian Cloud - Standard - Confluence (exact description)'
            ),
            new PpcPortalProductMapper.ProductInfo(
                'Jira Premium annual SOCIAL_IMPACT',
                'Atlassian Cloud - Premium - Jira Software (short social impact)'
            ),
            new PpcPortalProductMapper.ProductInfo(
                'Jira Premium annual SOCIAL_IMPACT (0-25 100.0% off, remaining 75.0% off) USD',
                'Atlassian Cloud - Premium - Jira Software (social impact)'
            )
        };
    }

    private static Map<String, Product2> productsByName() {
        List<String> names = new List<String>{
            'Atlassian Cloud - Marketplace Application',
            'Atlassian Data Center - Marketplace Application',
            'Atlassian Cloud - Premium - Jira Software',
            'Atlassian Cloud - Premium - Confluence',
            'Atlassian Data Center - Jira Software',
            'Atlassian Data Center - Confluence',
            'Atlassian Cloud - Standard - Confluence',
            'Atlassian Cloud - Standard - Confluence (exact description)',
            'Atlassian Cloud - Premium - Jira Software (short social impact)',
            'Atlassian Cloud - Premium - Jira Software (social impact)'
        };
        Map<String, Product2> products = new Map<String, Product2>();
        for (String name : names) {
            products.put(name, new Product2(Name = name));
        }
        return products;
    }
}
