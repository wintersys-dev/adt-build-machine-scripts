# Wintersys Agile Deployment Toolkit (ADT) — Use Case & Architecture Overview

## What It Is
The **Wintersys Agile Deployment Toolkit (ADT)** is a lightweight, POSIX-compliant shell automation framework that deploys production-ready web infrastructure across major cloud providers without heavy configuration-management dependencies.

## System Architecture

```mermaid
flowchart TB
    subgraph ControlPlane["Control & Orchestration"]
        BM["Build Machine<br/>(adt-build-machine-scripts)"]
        AS["Autoscaler Node<br/>(adt-autoscaler-scripts)"]
    end

    subgraph EdgeLayer["Edge & Ingress Layer (Optional)"]
        RP["Reverse Proxy / Authenticator<br/>(NGINX / Apache / Lighttpd + ModSecurity)"]
    end

    subgraph ComputeFleet["Auto-Scaling Webserver Fleet"]
        WS1["Webserver 1<br/>(adt-webserver-scripts)"]
        WS2["Webserver 2..N<br/>(adt-webserver-scripts)"]
    end

    subgraph DataLayer["Data & Shared State Layer"]
        DB[("Database Layer<br/>(MariaDB / MySQL / PostgreSQL<br/>Self-Managed or DBaaS)")]
        S3[("S3-Compatible Datastore<br/>(Config, Assets, Backups & Cache)")]
    end

    Internet(("End Users / HTTPS")) --> RP
    Internet --> WS1
    RP --> WS1
    RP --> WS2

    BM -- "1. Provisions via Cloud API & cloud-init" --> RP
    BM -- "1. Provisions via Cloud API & cloud-init" --> AS
    BM -- "1. Provisions via Cloud API & cloud-init" --> WS1
    BM -- "1. Provisions via Cloud API & cloud-init" --> DB

    AS -- "2. Scales Fleet Up / Down" --> WS2
    AS -. "Reads Metrics & State" .-> S3

    WS1 <--> DB
    WS2 <--> DB
    WS1 <--> S3
    WS2 <--> S3
    DB -- "Automated Backups" --> S3
```

### Plain-Text / Terminal View
```text
                         +-----------------------+

                         |     Build Machine     |
                         |  (Provision & Config) |
                         +-----------+-----------+
                                     |
           +-------------------------+-------------------------+

           |                         |                         |
           v                         v                         v
+--------------------+    +--------------------+    +--------------------+

|     Autoscaler     |    |   Reverse Proxy /  |    |   Database Node    |
| (Fleet Scaling)    |    |   Authenticator    |    | (MariaDB / MySQL / |
+---------+----------+    +---------+----------+    |  Postgres / DBaaS) |

          |                         |               +---------+----------+
          | Scales                  | Routes HTTPS            ^
          v                         v                         |
+------------------------------------------------+            |
|            Webserver Fleet (1 .. N)            +------------+

|  (NGINX / Apache / Lighttpd + PHP + Security)  |
+-----------------------+------------------------+
                        |
                        v
          +----------------------------+

          |   S3-Compatible Datastore  |
          | (Config, Assets & Backups) |
          +----------------------------+
```

## Core Use Cases

* **Rapid, Repeatable Infrastructure Provisioning:** Turn a fresh Ubuntu or Debian cloud instance into a hardened, production-ready web stack—complete with webservers (NGINX, Apache, or Lighttpd), PHP, and databases (MariaDB, MySQL, or PostgreSQL)—with a single build run.
* **Multi-Cloud Freedom (Zero Vendor Lock-In):** Deploy the exact same application architecture across multiple cloud providers (such as DigitalOcean, Linode, Vultr, Exoscale, and AWS) using a unified configuration format and S3-compatible object storage.
* **Automatic Horizontal Scaling:** Spin up and tear down additional webserver nodes automatically based on real-time traffic and resource load, while keeping uploaded media, sessions, and caches synchronized across the fleet.
* **Disaster Recovery & Automated Backups:** Continuously back up databases and application filesystems to S3-compatible datastores on hourly, daily, weekly, and monthly schedules—and restore an entire live environment from a backup archive onto fresh servers in minutes.
* **Hardened Security Out of the Box:** Automatically configure firewalls (UFW or iptables), intrusion prevention (Fail2Ban), ModSecurity web application firewalls, SSL/TLS certificates, and locked-down SSH and database permissions on every node.
* **CMS & Custom PHP Application Hosting:** Purpose-built to deploy and manage popular PHP platforms (such as WordPress, Joomla, Drupal, and Moodle) as well as custom PHP applications, whether starting from a clean ("virgin") install or a temporal backup snapshot.

## Who It Is For
* **DevOps Engineers & Sysadmins** who want transparent, auditable, zero-bloat POSIX shell automation instead of complex third-party orchestration layers.
* **Agencies & Developers** hosting multiple client sites who need fast, repeatable deployments, automated backups, and effortless migration between cloud providers.
