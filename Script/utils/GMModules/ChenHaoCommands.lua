---@class ChenHaoCommands
---@description GM称号调试命令模块：修改/查看PlayerController.ChenHaoShuJu属性
local ChenHaoCommands = {}

--- 服务端：设置ChenHaoShuJu中指定bool属性的值
--- @param self table GM对象
--- @param param string 格式: 属性名,值（如 YueKa,true / PaiHangBan,false）
--- @param PC userdata 玩家控制器
function ChenHaoCommands.S_ChenHaoSetBool(self, param, PC)
	ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== 开始[设置称号属性] ===")
	if not UGCGameSystem.IsServer() then
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】当前不是服务器端，跳过")
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== [设置称号属性]完毕(非服务端) ===")
		return
	end

	if not PC then
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】错误: PC为空")
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== [设置称号属性]完毕(PC为空) ===")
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
	ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】AttrName=" .. AttrName .. ", ValueStr=" .. ValueStr)

	local Value = nil
	if ValueStr == "true" or ValueStr == "1" then
		Value = true
	elseif ValueStr == "false" or ValueStr == "0" then
		Value = false
	else
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】错误: Value格式无效，期望 true/false/1/0，实际=" .. ValueStr)
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== [设置称号属性]完毕(值格式无效) ===")
		return
	end

	-- 确保ChenHaoShuJu存在
	if not PC.ChenHaoShuJu then
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】错误: ChenHaoShuJu为空")
		ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== [设置称号属性]完毕(ChenHaoShuJu为空) ===")
		return
	end

	local OldValue = PC.ChenHaoShuJu[AttrName]
	PC.ChenHaoShuJu[AttrName] = Value
	local NewValue = PC.ChenHaoShuJu[AttrName]
	ugcprint(string.format("【ChenHaoCommands+S_ChenHaoSetBool】%s: %s → %s", AttrName, tostring(OldValue), tostring(NewValue)))
	ugcprint("【ChenHaoCommands+S_ChenHaoSetBool】=== [设置称号属性]完毕 ===")
end

--- 服务端：查看当前ChenHaoShuJu所有属性
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function ChenHaoCommands.S_ChenHaoViewAll(self, param, PC)
	ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】=== 开始[查看称号属性] ===")
	if not UGCGameSystem.IsServer() then
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】当前不是服务器端，跳过")
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】=== [查看称号属性]完毕(非服务端) ===")
		return
	end

	if not PC then
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】错误: PC为空")
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】=== [查看称号属性]完毕(PC为空) ===")
		return
	end

	if not PC.ChenHaoShuJu then
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】错误: ChenHaoShuJu为空")
		ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】=== [查看称号属性]完毕(ChenHaoShuJu为空) ===")
		return
	end

	ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】====== ChenHaoShuJu属性列表 ======")
	ugcprint(string.format("【ChenHaoCommands+S_ChenHaoViewAll】  YueKa       = %s", tostring(PC.ChenHaoShuJu.YueKa)))
	ugcprint(string.format("【ChenHaoCommands+S_ChenHaoViewAll】  PaiHangBan  = %s", tostring(PC.ChenHaoShuJu.PaiHangBan)))
	ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】====== 属性列表结束 ======")
	ugcprint("【ChenHaoCommands+S_ChenHaoViewAll】=== [查看称号属性]完毕 ===")
end

return ChenHaoCommands