import json
from pathlib import Path
import plistlib
import subprocess
import tempfile
import uuid
import sys


def action(name, **params):
    return dict(WFWorkflowActionIdentifier="is.workflow.actions." + name,
                WFWorkflowActionParameters=params)


def token(value):
    return dict(WFSerializationType="WFTextTokenString", Value=dict(string=value))


def workflow(url, question, color):
    ask_id, result_id = (str(uuid.uuid4()).upper() for _ in range(2))
    source = dict(WFSerializationType="WFTextTokenAttachment",
                  Value=dict(Type="ActionOutput", OutputUUID=ask_id, OutputName="Provided Input"))
    result = token("\ufffc")
    result["Value"]["attachmentsByRange"] = {
        "{0, 1}": dict(Type="ActionOutput", OutputUUID=result_id, OutputName="Contents of URL")}
    headers = dict(WFSerializationType="WFDictionaryFieldValue",
                   Value=dict(WFDictionaryFieldValueItems=[
                       dict(WFItemType=0, WFKey=token("X-Cairn"), WFValue=token("shortcut"))]))
    actions = []
    body = {}
    if question:
        actions.append(action("ask", UUID=ask_id, WFAskActionPrompt=question, WFInputType="Text",
                              WFAllowsMultilineText=False))
        body = dict(WFHTTPBodyType="File", WFRequestVariable=source)
    actions.append(action("downloadurl", UUID=result_id, WFURL=token(url), WFHTTPMethod="POST",
                          WFHTTPHeaders=headers, **body))
    actions.append(action("showresult", Text=result))
    return dict(
        WFWorkflowMinimumClientVersion=900,
        WFWorkflowMinimumClientVersionString="900",
        WFWorkflowClientVersion="2600.0",
        WFWorkflowIcon=dict(WFWorkflowIconStartColor=color, WFWorkflowIconGlyphNumber=59650),
        WFWorkflowTypes=[], WFWorkflowImportQuestions=[], WFWorkflowInputContentItemClasses=[],
        WFWorkflowActions=actions)


directory = Path.home() / "Library/Application Support/Cairn"
origin = json.loads((directory / "config.json").read_text())["origin"]
with tempfile.TemporaryDirectory() as work:
    for name, route, question, color in [
        ("Ask Cairn", "/ask", "What would you like to ask?", 463140863),
        ("Draft for Cairn", "/draft", "What should I put on your watch?", 4292093695),
        ("Cairn Status", "/brief", None, 463140863),
    ]:
        if len(sys.argv)>1 and name not in sys.argv[1:]:
            continue
        source = Path(work) / (name + ".shortcut")
        source.write_bytes(plistlib.dumps(workflow(origin + route, question, color), fmt=plistlib.FMT_BINARY))
        subprocess.run(["shortcuts", "sign", "--mode", "anyone", "--input", source,
                        "--output", directory / source.name], check=True)
