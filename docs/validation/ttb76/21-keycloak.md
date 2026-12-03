# Keycloak on ttb76. 2026-12-02T20:19Z

Not installed here: ttb76 already runs RHBK (RHDP-provisioned) in namespace keycloak. Comparison and the features script instead.

## operator: manifest vs live
manifest: channel stable-v26.4, startingCSV rhbk-operator.v26.4.18-opr.2, Manual
live:     channel stable-v26.4, installedCSV rhbk-operator.v26.4.18-opr.2, Automatic

## instance: live Keycloak CR spec
    {
        "additionalOptions": [
            {
                "name": "enable-recovery",
                "value": "true"
            }
        ],
        "db": {
            "database": "keycloak",
            "host": "keycloak-pgsql",
            "passwordSecret": {
                "key": "password",
                "name": "keycloak-pgsql-user"
            },
            "usernameSecret": {
                "key": "user",
                "name": "keycloak-pgsql-user"
            },
            "vendor": "postgres"
        },
        "features": {
            "enabled": [
                "spiffe",
                "client-auth-federated"
            ]
        },
        "hostname": {
            "hostname": "sso.apps.ocp.ttb76.sandbox3447.opentlc.com",
            "strict": false,
            "strictBackchannel": false
        },
        "http": {
            "httpEnabled": false,
            "tlsSecret": "keycloak-tls"
        },
        "ingress": {
            "enabled": false
        },
        "instances": 1,
        "transaction": {
            "xaEnabled": true
        }
    }

manifest differences: the manual's CR names Secret keycloak-db (RHDP: keycloak-pgsql-user), otherwise identical (service-CA tlsSecret keycloak-tls, reencrypt Route, features on, ingress off).

## scripts/keycloak-enable-features.sh on an instance that already has them
enabled now: [spiffe client-auth-federated]   wanted: [spiffe client-auth-federated]
all features already enabled; nothing to do

## discovery
issuer: https://sso.apps.ocp.ttb76.sandbox3447.opentlc.com/realms/master
token exchange grant advertised: True
