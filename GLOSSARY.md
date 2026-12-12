# Device discovery

A caller can combine observations from several authorized networks.

## Language

**Machine** is a physical host that may run several **nodes**, including a system node and one embedded in Rex.

**Node** is a Tailscale identity within one tailnet. Its display name and addresses may change.

**View** is the set of **nodes** visible to one source at one instant, or the reason that observation failed.

**Access path** is a way to address a **node** from a particular **view**. The route taken by actual traffic needs separate evidence.
