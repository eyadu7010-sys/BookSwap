"""Exercise ShelfCircle's Firebase rules against disposable local emulator data."""
import json
import uuid
from urllib.error import HTTPError
from urllib.request import Request, urlopen

AUTH = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:"
DB = "http://127.0.0.1:8080/v1/projects/demo-shelfcircle/databases/(default)/documents/"


def request(url, method, payload=None, token=None, expected=200):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    data = json.dumps(payload).encode() if payload is not None else None
    try:
        with urlopen(Request(url, data=data, headers=headers, method=method), timeout=10) as res:
            status, body = res.status, res.read()
    except HTTPError as exc:
        status, body = exc.code, exc.read()
    assert status == expected, f"{method} {url}: expected {expected}, got {status}"
    return json.loads(body) if body else {}


def account(label):
    data = {"email": f"{label}-{uuid.uuid4().hex}@example.test",
            "password": uuid.uuid4().hex, "returnSecureToken": True}
    user = request(AUTH + "signUp?key=demo", "POST", data)
    request(AUTH + "signInWithPassword?key=demo", "POST", data)
    request(AUTH + "signInWithPassword?key=demo", "POST",
            dict(data, password="incorrect"), expected=400)
    return user["localId"], user["idToken"]


def fields(values):
    return {"fields": {k: {"stringValue": v} for k, v in values.items()}}


if __name__ == "__main__":
    owner, first = account("owner")
    reader, second = account("reader")
    _, outsider = account("outsider")
    print("PASS email sign-up, sign-in and wrong-password rejection", flush=True)
    url = DB + "listings/" + uuid.uuid4().hex
    listing = dict(owner=owner, name="Reader", title="Dune", book="/works/A",
                   wantedTitle="Emma", wants="/works/B", condition="Good",
                   photo="", status="open", reservedBy="")
    request(url, "PATCH", fields(listing), first)
    request(url, "GET", token=second)
    request(url, "GET", expected=403)
    print("PASS listing creation and authenticated reading", flush=True)
    reserved = dict(listing, status="reserved", reservedBy=reader)
    request(url, "PATCH", fields(reserved), second)
    request(url, "PATCH", fields(listing), outsider, expected=403)
    request(url, "DELETE", token=first, expected=403)
    request(url, "PATCH", fields(listing), second)
    request(url, "DELETE", token=first)
    print("PASS reserve, cancellation ownership and removal", flush=True)
    members = sorted([owner, reader])
    thread = DB + "threads/" + "_".join(members)
    request(thread, "PATCH", {"fields": {"members": {"arrayValue": {
        "values": [{"stringValue": uid} for uid in members]}}}}, first)
    request(thread, "GET", token=second)
    request(thread, "GET", token=outsider, expected=403)
    print("PASS private conversation access", flush=True)
