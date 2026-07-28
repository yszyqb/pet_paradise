---@class ChenHaoCommands
---@description GM称号调试命令模块：修改/查看PlayerController.ChenHaoShuJu属性
local ChenHaoCommands = {}

--- 服务端：设置ChenHaoShuJu中指定bool属性的值
--- @param self table GM对象
--- @param param string 格式: 属性名,值（如 YueKa,true / PaiHangBan,false）
--- @param PC userdata 玩家控制器
function ChenHaoCommands.S_ChenHaoSetBool(self, param, PC)
	--[[ output log disabled ]]
	if not UGCGameSystem.IsServer() then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return
	end

	if not PC then
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】错误: PC为空")
		--[[ output log disabled ]]
		return
	end

	local AttrName, ValueStr = string.match(param, "([^,]+),([^,]+)")
	if not AttrName or not ValueStr then
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】参数格式错误，期望: AttrName,true/false")
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== [设置称号属性]完毕(参数错误) ===")
		return
	end
	AttrName = AttrName:match("^%s*(.-)%s*$") -- trim空格
	ValueStr = ValueStr:match("^%s*(.-)%s*$")
	--[[ output log disabled ]]

	local Value = nil
	if ValueStr == "true" or ValueStr == "1" then
		Value = true
	elseif ValueStr == "false" or ValueStr == "0" then
		Value = false
	else
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】错误: Value格式无效，期望 true/false/1/0，实际=" .. ValueStr)
		--[[ output log disabled ]]
		return
	end

	-- 确保ChenHaoShuJu存在
	if not PC.ChenHaoShuJu then
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】错误: ChenHaoShuJu为空")
		--[[ output log disabled ]]
		return
	end

	local OldValue = PC.ChenHaoShuJu[AttrName]
	PC.ChenHaoShuJu[AttrName] = Value
	local NewValue = PC.ChenHaoShuJu[AttrName]
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

--- 服务端：查看当前ChenHaoShuJu所有属性
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function ChenHaoCommands.S_ChenHaoViewAll(self, param, PC)
	--[[ output log disabled ]]
	if not UGCGameSystem.IsServer() then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return
	end

	if not PC then
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】错误: PC为空")
		--[[ output log disabled ]]
		return
	end

	if not PC.ChenHaoShuJu then
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】错误: ChenHaoShuJu为空")
		--[[ output log disabled ]]
		return
	end

	--[[ output log disabled ]]
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

return ChenHaoCommands