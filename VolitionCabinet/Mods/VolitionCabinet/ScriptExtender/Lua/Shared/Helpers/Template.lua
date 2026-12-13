---@class HelperTemplate: Helper
VCHelpers.Template = _Class:Create("HelperTemplate", Helper)

-- This table will get lazy loaded with table of template Name keys to UUID/template Id values.
VCHelpers.Template.TemplateNameToUUID = nil

--- Check if a string/potential UUID has a template.
---@param str string The string to check.
---@return boolean
function VCHelpers.Template:HasTemplate(str)
    return Ext.Template.GetTemplate(str) ~= nil
end

--- Delete ALL entities whose templateID match the given template UUID.
---@param templateUUID string The UUID of the template to delete.
---@return void
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; no-ops on the client.
function VCHelpers.Template:DeleteAllMatchingTemplates(templateUUID)
    if not Ext.IsServer() then return end
    local entities = Ext.Entity.GetAllEntitiesWithComponent("ServerItem")
    for _, entity in pairs(entities) do
        if
            entity
            and entity.ServerItem
            and entity.ServerItem.Template
            and entity.ServerItem.Template.Id == templateUUID
        then
            VCWarn(0, "Deleting entity: " .. entity.ServerItem.Template.Name)
            Osi.RequestDelete(entity.Uuid.EntityUuid)
        end
    end
end

local VANILLA_PATTERNS = {}
do
    local folderNames = { "Public", "Mods", "Shared", "SharedDev" }
    local modNames = {
        "GustavX",
        "Gustav",
        "GustavDev",
        "Shared",
        "SharedDev",
        "Honour",
        "HonourX",
        "MainUI",
        "ModBrowser",
    }
    for i = 1, #folderNames do
        local folder = folderNames[i]
        for j = 1, #modNames do
            VANILLA_PATTERNS[#VANILLA_PATTERNS + 1] = folder .. "/" .. modNames[j]
        end
    end
end

local sfind = string.find

--- Get all vanilla or modded templates based on the filename.
---@param isVanilla boolean If true, get vanilla templates; otherwise, get modded templates.
---@return table A list of template IDs.
function VCHelpers.Template:GetTemplatesByType(isVanilla)
    local templates = Ext.Template.GetAllRootTemplates()
    local filteredTemplates = {}
    local outCount = 0
    local patternCount = #VANILLA_PATTERNS
    local skipReason = isVanilla and "not vanilla" or "vanilla"

    for templateId, templateData in pairs(templates) do
        local filename = templateData.FileName
        local isVanillaFile = false
        if filename then
            for i = 1, patternCount do
                if sfind(filename, VANILLA_PATTERNS[i], 1, true) ~= nil then
                    isVanillaFile = true
                    break
                end
            end
        end

        if isVanilla == isVanillaFile then
            outCount = outCount + 1
            filteredTemplates[outCount] = templateId
        else
            VCWarn(1, "Skipping template: %s (probably %s)", templateId, skipReason)
        end
    end
    return filteredTemplates
end

--- Get all vanilla templates.
---@return table A list of vanilla template IDs.
function VCHelpers.Template:GetAllVanillaTemplates()
    return self:GetTemplatesByType(true)
end

--- Get all modded templates.
---@return table A list of modded template IDs.
function VCHelpers.Template:GetAllModdedTemplates()
    return self:GetTemplatesByType(false)
end

---@class TemplateData
---@field Id string
---@field Stats any
---@field Name string

--- Generate a table of template Name keys to UUID/template Id values.
---@return table<string, TemplateData>
function VCHelpers.Template:CreateTemplateNameToTemplateIDTable()
    local templates = Ext.Template.GetAllRootTemplates()
    local templateNameToUUID = {}
    for templateId, templateData in pairs(templates) do
        if templateData.TemplateType == "item" then
            templateNameToUUID[templateData.Name] = {
                Id = templateId,
                Stats = templateData.Stats,
                Name = Ext.Loca.GetTranslatedString(templateData.DisplayName.Handle.Handle),
            }
        end
    end
    -- local fullFileName = 'template-name-to-uuid-' .. Ext.Utils.MonotonicTime() .. '.json'
    -- Ext.IO.SaveFile(fullFileName, Ext.DumpExport(templateNameToUUID))
    -- VCDebug(0, "Dumped template name to UUID table to " .. fullFileName)

    return templateNameToUUID
end

---@param templateUuid string
---@return string|nil
function VCHelpers.Template:IsCharacterTemplate(templateUuid)
    if not templateUuid or templateUuid == "" then return nil end
    local template = Ext.Template.GetTemplate(templateUuid)
    if not template then return nil end
    return template.TemplateType == "character"
end

table.lazyLoad(VCHelpers.Template, "TemplateNameToUUID", function()
    return VCHelpers.Template:CreateTemplateNameToTemplateIDTable()
end)
