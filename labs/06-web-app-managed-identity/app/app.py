"""Lab 06 web app: reads one blob with its managed identity and shows it.

There is no connection string, key or secret anywhere. The storage account URL,
container and blob name come from app settings, and DefaultAzureCredential picks
up the web app's managed identity at runtime.

Author: Darius James
"""

import os

from azure.core.exceptions import ClientAuthenticationError, HttpResponseError
from azure.identity import DefaultAzureCredential
from azure.storage.blob import BlobServiceClient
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
    client = BlobServiceClient(account_url=account_url, credential=DefaultAzureCredential())
    try:
        data = client.get_blob_client(container, blob).download_blob().readall().decode("utf-8")
        return jsonify(status="ok", blob=f"{container}/{blob}", content=data)
    except (ClientAuthenticationError, HttpResponseError) as err:
        code = getattr(err, "status_code", None) or 500
        return jsonify(status="error", code=code, reason=getattr(err, "reason", str(err))), code


@app.get("/health")
def health():
    return jsonify(status="ok")
