local pt={db={autoRepair=true,messages=true,tooltipPrices=true}}
function pt:RegisterModule(name,module) self[name]=module end
function pt:Print(text) self.message=text end
function pt:ItemID() return 1 end
function GetLocale() return "deDE" end
for _,file in ipairs({"Locales.lua","Vendor.lua","Tooltips.lua"}) do
    assert(loadfile(file))("PatchTools",pt)
end
assert(pt:FormatMoney(0)=="0 Kupfer")
assert(pt:FormatMoney(99)=="99 Kupfer")
assert(pt:FormatMoney(100)=="1 Silber")
assert(pt:FormatMoney(10000)=="1 Gold")
assert(pt:FormatMoney(10001)=="1 Gold 1 Kupfer")
local expected="120 Gold 4 Silber 56 Kupfer"
assert(pt:FormatMoney(1200456)==expected)
function CanMerchantRepair() return true end
function GetRepairAllCost() return 1200456,true end
function GetMoney() return 1200456 end
function RepairAllItems(guild) assert(guild==false) end
pt.Vendor.owner=pt
pt.Vendor:Repair()
assert(pt.message:find(expected,1,true))
function GetItemInfo() return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,1200456 end
local tip={GetItem=function() return "Test","item:1" end,
    AddDoubleLine=function(self,_,text) self.price=text end}
pt.Tooltips:Decorate(tip)
assert(tip.price==expected)
pt.locale="enUS"
assert(pt:FormatMoney(1200456)=="120 gold 4 silver 56 copper")
function GetCoinTextureString(n) return "legacy"..n end
assert(pt:FormatMoney(42)=="legacy42")
C_CurrencyInfo={GetCoinTextureString=function(n) return "modern"..n end}
assert(pt:FormatMoney(42)=="modern42")
print("PASS: repair and price formatting, modern and legacy coin APIs, German/English fallback")
