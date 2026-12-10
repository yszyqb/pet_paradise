---@class OasisPetVoucher_C:UGCBattleItemHandleBase
--Edit Below--
local OasisPetVoucher = {}

--- 当物品开始使用时回调，可重载并自定义(服务端生效)
--- 绿洲币宠物自选卷：此处不扣券、不发宠，只把玩家带到现有绿洲币宠物页，
--- 由玩家在青龙/白虎/九尾狐中选择一只后走服务端券兑换事务（CF_KHDRPC.ServerRPC_ExchangeOasisPetWithVoucher）。
--- 券的权威扣除、永久购买位写入与存档合并全部在服务端事务内完成，客户端页面不直接扣减库存。
function OasisPetVoucher:UGC_OnStartUse()
    OasisPetVoucher.SuperClass.UGC_OnStartUse(self)
    if not UGCGameSystem.IsServer() then
        return
    end

    local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件
    local PlayerController = OwnBackpackComponent and OwnBackpackComponent:GetOwner() or nil -- 当前玩家控制器
    if not PlayerController then
        ugcprint("【OasisPetVoucher+UGC_OnStartUse】错误: PlayerController为空，无法打开绿洲币宠物自选页")
        return
    end

    -- 只请求客户端打开券模式页面；RPC 目标函数位于 CF_FWDRPC.ClientOpenOasisPetVoucherPage。
    -- 页面打开失败不影响道具库存：本回调不写背包、不写存档、不扣券。
    local requestOk, requestError = pcall(function()
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenOasisPetVoucherPage")
    end)
    if not requestOk then
        ugcprint("【OasisPetVoucher+UGC_OnStartUse】错误: 请求打开绿洲币宠物自选页异常, Error=" .. tostring(requestError))
        return
    end
    ugcprint("【OasisPetVoucher+UGC_OnStartUse】分支: 已请求打开绿洲币宠物自选页, PlayerController=" .. tostring(PlayerController))
end

return OasisPetVoucher
