here is a list of MCP server that you should make use of
    1. context7 # use this MCP server to find documentation such as for terraform OCI
    2. Sequential Thinking # use this MCP server for brainstorming and planning your terraform architecture
    3. Memory # use this MCP server for storing and recalling information about your terraform configurations

this project is to set up a Kubernetes cluster on Oracle Cloud Infrastructure (OCI) using Terraform.
the kubernetes cluster is only accessible within the private network, accessible only via bastion host.

cilium will be install after the kubernetes cluster is up and running, using the cilium cli tool.