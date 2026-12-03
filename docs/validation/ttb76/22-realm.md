# The realm on ttb76. 2026-12-02T20:19Z

Passwords were generated for this run and are not recorded.

$ scripts/realm-apply.sh examples/hermes/tools.tsv
keycloakrealmimport.k8s.keycloak.org/agentsec created
waiting for the import Job to finish (realm agentsec)
realm agentsec imported

## what the import created
[
    {
        "message": "",
        "status": "True",
        "type": "Done"
    },
    {
        "message": "",
        "status": "False",
        "type": "Started"
    },
    {
        "message": "",
        "status": "False",
        "type": "HasErrors"
    }
]

## a token for the operator (scripts/kc-token.sh | scripts/decode-jwt.sh)
<stdin>:9: DeprecationWarning: datetime.datetime.utcfromtimestamp() is deprecated and scheduled for removal in a future version. Use timezone-aware objects to represent datetimes in UTC: datetime.date
decode: Expecting value: line 1 column 1 (char 0)      ]
    },
    "agentsec-agentops/telemetry-mcp": {
      "roles": [
        "tool:get_all_pump_status",
        "tool:get_plant_safety_status",
        "tool:get_reservoir_level",
        "tool:get_valve_positions",
        "tool:get_water_quality",
        "tool:get_pump_status"
      ]
    }
  },
  "scope": "roles groups",
  "sid": "ab8aebf3-5c5f-009a-b9f5-28a733a2d562",
  "typ": "Bearer"
}

