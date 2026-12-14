"""Lab 07 web app: the lab 06 app, now sending telemetry to Application Insights.

Telemetry is sent with the web app's managed identity, because local
authentication (the instrumentation key) is switched off on the Application
Insights resource. As in lab 06, there is no secret anywhere.

Author: Darius James
"""

import os

from azure.core.exceptions import ClientAuthenticationError, HttpResponseError
from azure.identity import DefaultAzureCredential
from azure.storage.blob import BlobServiceClient

credential = DefaultAzureCredential()

# Must run before Flask is imported, so requests are instrumented automatically.
if os.environ.get("APPLICATIONINSIGHTS_CONNECTION_STRING"):
    from azure.monitor.opentelemetry import configure_azure_monitor

    configure_azure_monitor(credential=credential)

from flask import Flask, jsonify

app = Flask(__name__)


def _settings() -> tuple[str, str, str]:
    return (
        os.environ["STORAGE_ACCOUNT_URL"],
        os.environ["CONTAINER_NAME"],
        os.environ["BLOB_NAME"],
    )


@app.get("/")
def read_blob():
    account_url, container, blob = _settings()
    client = BlobServiceClient(account_url=account_url, credential=credential)
    try:
        data = client.get_blob_client(container, blob).download_blob().readall().decode("utf-8")
        return jsonify(status="ok", blob=f"{container}/{blob}", content=data)
    except (ClientAuthenticationError, HttpResponseError) as err:
        code = getattr(err, "status_code", None) or 500
        return jsonify(status="error", code=code, reason=getattr(err, "reason", str(err))), code


@app.get("/health")
def health():
    return jsonify(status="ok")
