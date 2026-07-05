export const textEditSmokeEval = {
  name: "textedit-smoke",
  prompt:
    "Open TextEdit, type 'Rangent can control the Mac', write the same text to ~/RangentDemo/textedit-smoke.txt, and verify the file exists.",
  expectedEvidence: [
    "permissions.status",
    "apps.open",
    "apps.activate",
    "input.type",
    "files.write",
    "verify.fileExists"
  ]
};
