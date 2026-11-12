# Introduction
The EU Central Platform hosts the Dataset Catalogue, which compiles metadata (Datasets) from member states, European institutions, third countries, and research infrastructures. 
Additionally, the key functionalities include completing and submitting Data Access and Data Request applications for assessment and decision-making by relevant Health Data Access Bodies.

## Catalogue creation
The Central Platform is designed to support multiple catalogues, each corresponding to a specific cross-border gateway. Each catalogue can contain multiple datasets.
For a catalogue to work as expected, it must be created in the Central Platform (hdeu-hub-repo project) and the appropriate mapping record must be created in the Central Dispatcher instance.
For the creation of the catalogues, the following steps should be followed:

### Option 1 (UI): 
Login as an EC Admin (a user with the data-admin role, such as the preconfigured `local_admin` user), navigate to Administration Panel and from there to the Catalogue Management option, then select Create new Catalogue. This functionality is available in Release 8 of the Central Platform.
Set the Domibus ID to the party id of the cross-border gateway (`greece_ap` in the starter kit's collections; there's no Domibus here, so any value works locally).
Saving the form creates the catalogue in the Central Platform (hdeu-hub-repo project) together with its mapping record in the Central Dispatcher instance, so no separate mapping request is needed.
The dataset requests of the hdeu-hub-repo postman collection are preconfigured with the catalogue ID `e844e83e-a88f-47dd-a362-bf102d001096`: set the Catalogue ID of the form to that value if you want to use them without changes.

### Option 2 (API):
Catalogue creation in Central Platform via hdeu-hub-repo API:
   1. Use the postman collection for hdeu-hub-repo project [HealthData Hdeu-Hub-Repo Starter Kit.postman_collection.json](Postman_Collections/HealthData%20Hdeu-Hub-Repo%20Starter%20Kit.postman_collection.json)
        and the following request: Create/Update Catalogue. The collection is preconfigured to create the appropriate catalogue.
   2. The catalogue ID is the one that is used in the mapping record in the Central Dispatcher instance.
        Use the postman collection [HealthData Central-Dispatcher Starter Kit.postman_collection.json](Postman_Collections/HealthData%20Central-Dispatcher%20Starter%20Kit.postman_collection.json) and the following request: Create Catalog Mapping (GR).
        Again, The collection is preconfigured to create the appropriate catalogue mapping.

## Dataset creation
The datasets are created in the Central Platform and are associated with a specific catalogue, and they are used in the Data Access and Data Request applications.

### Hub Repo API:
You can directly create a dataset in the Central Platform via the hdeu-hub-repo API:
  1. Use the postman collection for hdeu-hub-repo project [HealthData Hdeu-Hub-Repo Starter Kit.postman_collection.json](Postman_Collections/HealthData%20Hdeu-Hub-Repo%20Starter%20Kit.postman_collection.json)
       and the following request: Create Dataset. Depending on the dataset format (ttl, xml, n-triples etc.) provide also the corresponding content type in the request headers.

## Dataset update
### Hub Repo API:
You can directly update a dataset in the Central Platform via the hdeu-hub-repo API:
1. Use the postman collection for hdeu-hub-repo project [HealthData Hdeu-Hub-Repo Starter Kit.postman_collection.json](Postman_Collections/HealthData%20Hdeu-Hub-Repo%20Starter%20Kit.postman_collection.json)
   and the following request: Update Dataset By Original Id, with its `originalId` query parameter set to the `id` returned by Create Dataset. Depending on the dataset format (ttl, xml, n-triples etc.) provide also the corresponding content type in the request headers.

## Dataset deletion
### Hub Repo API:
You can directly delete a dataset in the Central Platform via the hdeu-hub-repo API:
1. Use the postman collection for hdeu-hub-repo project [HealthData Hdeu-Hub-Repo Starter Kit.postman_collection.json](Postman_Collections/HealthData%20Hdeu-Hub-Repo%20Starter%20Kit.postman_collection.json)
   and the following request: Delete Dataset, with the `id` returned by Create Dataset at the end of its URL.

