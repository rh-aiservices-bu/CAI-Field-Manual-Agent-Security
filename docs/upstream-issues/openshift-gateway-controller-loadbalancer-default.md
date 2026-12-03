# OpenShift Gateway API: a Gateway's Service defaults to LoadBalancer

**Component:** OpenShift 4.22 gateway controller (`openshift.io/gateway-controller/v1`, Istio-based), GatewayClass `data-science-gateway-class` from RHOAI 3.5.
**Status:** not yet filed; a documentation note at most.

## Summary

A Gateway created without the `networking.istio.io/service-type` annotation gets a `LoadBalancer` Service. On a cluster with no load-balancer provider the Service never receives an address and the Gateway reports `Programmed=False` indefinitely, with no condition message pointing at the Service type.

## Workaround

`metadata.annotations: networking.istio.io/service-type: ClusterIP` on the Gateway when it is only reached inside the cluster.

## Evidence

Observed on the workshop clusters; `manifests/a5-tools/gateway/gateway.yaml.tmpl` carries the annotation. CAI Field Manual for Agent Security, chapter "Tools Through One Door", Issue 2.
