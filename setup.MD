## Base Setup

### Here, we would like to automate the process of checking with falco the sleep infinity alert.

### Prerequisites (if you have them, skip this part)

- Docker

https://docs.docker.com/desktop/

- macOS or Linux (missing tools are installed with Homebrew)

https://brew.sh/


### Important files 
| File | Description |
|---|---|
| `setup.sh` | Installs tools, starts minikube, installs Falco with Helm |
| `test.sh` | Deploys the test pod and checks that Falco raises the expected alert |
| `clean_up.sh` | Stops the test pod, Falco and the cluster |
| `falco_rule.yaml` | Custom Falco rule that detects the sleep process |
| `sleep_pod.yaml` | Test pod that runs `sleep infinity` |

### How to recreate

Allow permission to run the script:

```bash
chmod +x ./setup.sh
```

```bash
chmod +x ./test.sh
```

```bash
chmod +x ./clean_up.sh
```

To make it simpler and automated, we have all the commands inside the 3 .sh files:

```bash
./setup.sh
```

```bash
./test.sh
```

```bash
./clean_up.sh
```
