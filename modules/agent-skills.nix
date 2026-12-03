{ lib, janestreet-agent-skills, ... }:

let
  janeStreetSkills = lib.filterAttrs
    (name: type: type == "directory" && builtins.pathExists "${janestreet-agent-skills}/${name}/SKILL.md")
    (builtins.readDir janestreet-agent-skills);

  targetDirs = [
    ".claude/skills"
    ".gemini/config/skills"
    ".codex/skills"
  ];
in
{
  home.file = lib.mergeAttrsList (
    map (
      dir:
      lib.mapAttrs' (name: _: lib.nameValuePair "${dir}/${name}" {
        source = "${janestreet-agent-skills}/${name}";
      }) janeStreetSkills
    ) targetDirs
  );
}
