/**
 * Created by peterfriberg on 2024-09-03.
 */

public with sharing class PpcPortalProductMapper {

    @TestVisible private static final String DATA_CENTER_DEFAULT_KEY = '__DEFAULT_DATACENTER__';
    private static final Pattern TRAILING_CURRENCY_PARENTHESIS = Pattern.compile('\\s*\\([A-Z]{3},[^)]*\\)\\s*$');

    private static PpcPortalProductMapper instance;
    private final Set<String> partnerProducts = new Set<String>();    // Set of all unique partner products
    private final Set<String> salesforceProducts = new Set<String>(); // Set of all unique Salesforce products
    private final Map<String, Product2> productByNameMapping;         // Mapping from Salesforce Product Name to Product2 records
    private final Product2 defaultCloudProduct;
    private final Product2 defaultDataCenterProduct;
    private final List<ProductInfo> productInfos = new List<ProductInfo>();

    public static PpcPortalProductMapper getInstance() {
        if (instance == null) {
            instance = new PpcPortalProductMapper();
        }
        return instance;
    }

    public PpcPortalProductMapper() {
        prepareProductNameMapping();
        this.productByNameMapping = prepareProductByNameMapping();
        this.defaultCloudProduct = getDefaultCloudProduct();
        this.defaultDataCenterProduct = getDefaultDataCenterProduct();
    }

    @TestVisible
    private PpcPortalProductMapper(List<ProductInfo> infos, Map<String, Product2> productsByName) {
        this.productInfos.addAll(infos);
        this.productByNameMapping = productsByName;
        this.defaultCloudProduct = getDefaultCloudProduct();
        this.defaultDataCenterProduct = getDefaultDataCenterProduct();
    }

    @TestVisible
    private void prepareProductNameMapping() {
        Map<String, PpcProductToSalesforceMapping__mdt> rows = PpcProductToSalesforceMapping__mdt.getAll();
        for (PpcProductToSalesforceMapping__mdt row : rows.values()) {
            String prodName = row.ProductName__c;
            String salesforceProduct = row.SalesforceProductName__c;
            partnerProducts.add(prodName);
            salesforceProducts.add(salesforceProduct);
            this.productInfos.add(new ProductInfo(prodName, salesforceProduct));
        }

        System.debug('Products: ' + partnerProducts);
    }

    @TestVisible
    private Map<String, Product2> prepareProductByNameMapping() {
        Map<String, Product2> result = new Map<String, Product2>();
        List<Product2> salesforceProducts = new List<Product2>([
            SELECT Id, Name, Family
            FROM Product2
            WHERE Name IN :salesforceProducts
        ]);
        System.debug('Found ' + salesforceProducts.size() + ' Salesforce products.');
        for (Product2 product : salesforceProducts) {
            result.put(product.Name, product);
            System.debug('SF Product: ' + product.Name + ' => ' + product.Id);
        }
        return result;
    }


    public PortalProductMapper.MappingResult mapProduct(String fullProductName) {
        PortalProductMapper.MappingResult result = new PortalProductMapper.MappingResult();
        String description = fullProductName == null ? null : fullProductName.trim();
        result.portalProduct = description;

        for (String candidate : candidateKeys(description)) {
            List<ProductInfo> productSearchResult = searchProductInfos(true, candidate);
            if (productSearchResult.size() == 1) {
                return applySingleMatch(result, productSearchResult[0], candidate);
            }
            if (productSearchResult.size() > 1) {
                result.found = false;
                result.info = '[E] Multiple products found for product: ' + candidate + '.';
                System.debug('### MULTIPLE PRODUCTS FOUND! ' + candidate);
                return result;
            }
        }

        result.info = '[D] Product name unknown: ' + description + '.';
        System.debug('### SETTING DEFAULT PRODUCT! ' + description);
        result.found = true;
        result.product = isDataCenterDescription(description) && defaultDataCenterProduct != null
            ? defaultDataCenterProduct
            : defaultCloudProduct;
        return result;
    }

    private PortalProductMapper.MappingResult applySingleMatch(
        PortalProductMapper.MappingResult result,
        ProductInfo match,
        String candidate
    ) {
        result.portalProduct = candidate;
        String salesforceProductName = match.salesforceProductName;
        if (salesforceProductName != null) {
            result.found = true;
            result.product = productByNameMapping.get(salesforceProductName);
            result.info = 'Success';
            System.debug('### FOUND! ' + result.product);
        } else {
            result.found = false;
            result.info += '[K] Found mapping but NO Salesforce product id found for Salesforce product: ' + salesforceProductName;
            System.debug('### FOUND (' + candidate + ')in Metadata. NOT FOUND (' + salesforceProductName + ') as Product2!');
        }
        return result;
    }

    @TestVisible
    private static List<String> candidateKeys(String description) {
        List<String> keys = new List<String>();
        if (String.isBlank(description)) {
            return keys;
        }
        keys.add(description);
        String withoutCurrencySuffix = stripTrailingCurrencyParenthesis(description);
        if (withoutCurrencySuffix != description) {
            keys.add(withoutCurrencySuffix);
        }
        return keys;
    }

    @TestVisible
    private static String stripTrailingCurrencyParenthesis(String description) {
        Matcher matcher = TRAILING_CURRENCY_PARENTHESIS.matcher(description);
        if (!matcher.find()) {
            return description;
        }
        return description.substring(0, matcher.start()).trim();
    }

    @TestVisible
    private static Boolean isDataCenterDescription(String description) {
        if (String.isBlank(description)) {
            return false;
        }
        return description.contains('(Data Center)') || description.endsWith('DATACENTER');
    }

    @TestVisible
    private Product2 getDefaultCloudProduct() {
        List<ProductInfo> searchProductInfos = searchProductInfos(true, null);
        System.debug('getDefaultCloudProduct: ' + searchProductInfos);
        if (searchProductInfos.size() == 1) {
            Product2 product = productByNameMapping.get(searchProductInfos[0].salesforceProductName);
            return product;
        }
        return null;
    }

    @TestVisible
    private Product2 getDefaultDataCenterProduct() {
        List<ProductInfo> searchProductInfos = searchProductInfos(true, DATA_CENTER_DEFAULT_KEY);
        if (searchProductInfos.size() == 1) {
            return productByNameMapping.get(searchProductInfos[0].salesforceProductName);
        }
        return null;
    }

    @TestVisible
    private List<ProductInfo> searchProductInfos(
        Boolean matchProduct, String productName
    ) {
        List<ProductInfo> result = new List<ProductInfo>();
        for (ProductInfo info : productInfos) {
            if ((!matchProduct || (productName == null && info.salesforceProductName == null) || (info.productName == productName))) {
                result.add(info);
            }
        }
        return result;
    }

    public class ProductInfo {
        @AuraEnabled public String productName;
        @AuraEnabled public String salesforceProductName;

        public ProductInfo(String productName, String salesforceProductName) {
            this.productName = productName;
            this.salesforceProductName = (salesforceProductName != null && salesforceProductName.containsIgnoreCase('null')) ? null : salesforceProductName;
        }
    }

}
