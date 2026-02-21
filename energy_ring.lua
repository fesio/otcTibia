-- ============================================================
-- Energy Ring – Paladin | OTCv8 vBot script
-- Wzorowany na dynamice Might Ring (automatyczne zakładanie
-- i zdejmowanie pierścienia w zależności od HP postaci).
--
-- Funkcje:
--   • Automatyczne zakładanie Energy Ring gdy HP < próg dolny
--   • Automatyczne zdejmowanie gdy HP > próg górny
--   • Zapamiętywanie i przywracanie poprzedniego pierścienia
--   • Wyszukiwanie Energy Ring w kontenerach (plecak)
--   • Śledzenie ładunków (charges) pierścienia
--   • Cooldown między kolejnymi przełączeniami
--   • Panel konfiguracyjny w UI bota
-- ============================================================

-- ──────────────────────────────────────────────────────────
-- Konfiguracja domyślna
-- ──────────────────────────────────────────────────────────
local ENERGY_RING_ID      = 3051   -- ID Energy Ring
local DEFAULT_HP_EQUIP    = 30     -- % HP – zakładanie pierścienia
local DEFAULT_HP_UNEQUIP  = 50     -- % HP – zdejmowanie pierścienia
local SWITCH_COOLDOWN_MS  = 1500   -- minimalny odstęp między przełączeniami (ms)
local CHECK_INTERVAL_MS   = 200    -- częstotliwość sprawdzania (ms)

-- ──────────────────────────────────────────────────────────
-- Stan lokalny
-- ──────────────────────────────────────────────────────────
local energyRingState = {
    previousRingId  = nil,   -- ID pierścienia, który był założony przed Energy Ring
    lastSwitchTime  = 0,     -- timestamp ostatniego przełączenia
    isEquipped      = false, -- czy Energy Ring jest aktualnie założony przez nas
    chargesLeft     = nil,   -- ładunki aktualnego Energy Ring (jeśli znane)
    totalEquips     = 0,     -- licznik założeń od startu bota
}

-- ──────────────────────────────────────────────────────────
-- Pomocnicze funkcje
-- ──────────────────────────────────────────────────────────

-- Zwraca aktualny pierścień w slocie finger lub nil
local function getCurrentRing()
    return getInventoryItem(SlotFinger)
end

-- Zwraca aktualny czas w milisekundach
local function getCurrentTimeMs()
    return os.clock() * 1000
end

-- Zwraca true jeśli upłynął cooldown od ostatniego przełączenia
local function cooldownPassed()
    return (getCurrentTimeMs() - energyRingState.lastSwitchTime) >= SWITCH_COOLDOWN_MS
end

-- Szuka Energy Ring w otwartych kontenerach (plecaku).
-- Zwraca {container, slot} lub nil gdy nie znaleziono.
local function findEnergyRingInContainers()
    for i = 0, 15 do
        local container = g_game.getContainer(i)
        if container then
            for slot = 0, container:getCapacity() - 1 do
                local item = container:getItem(slot)
                if item and item:getId() == ENERGY_RING_ID then
                    return {container = container, slot = slot, item = item}
                end
            end
        end
    end
    return nil
end

-- Zakłada Energy Ring – najpierw sprawdza slot finger, potem kontenery
local function equipEnergyRing()
    if not cooldownPassed() then return false end

    local ring = getCurrentRing()

    -- Jeśli już mamy Energy Ring – nic nie rób
    if ring and ring:getId() == ENERGY_RING_ID then
        energyRingState.isEquipped = true
        return true
    end

    -- Zapamiętaj poprzedni pierścień
    energyRingState.previousRingId = ring and ring:getId() or 0

    -- Spróbuj założyć Energy Ring ze slotu finger (na wypadek gdyby był już tam)
    -- lub znajdź go w kontenerach
    local found = findEnergyRingInContainers()
    if found then
        -- Przesuń przedmiot z kontenera do slotu finger
        g_game.move(found.item, {x = 65535, y = SlotFinger, z = 0}, 1)
        energyRingState.lastSwitchTime = getCurrentTimeMs()
        energyRingState.isEquipped    = true
        energyRingState.totalEquips   = energyRingState.totalEquips + 1
        return true
    end

    -- Fallback: spróbuj przez equipItemId (jeśli implementacja to obsługuje)
    if g_game.equipItemId then
        local ok = pcall(function() g_game.equipItemId(ENERGY_RING_ID, SlotFinger) end)
        if ok then
            energyRingState.lastSwitchTime = getCurrentTimeMs()
            energyRingState.isEquipped    = true
            energyRingState.totalEquips   = energyRingState.totalEquips + 1
            return true
        end
    end

    return false
end

-- Zdejmuje Energy Ring i przywraca poprzedni pierścień
local function unequipEnergyRing()
    if not cooldownPassed() then return false end

    local ring = getCurrentRing()
    if not ring or ring:getId() ~= ENERGY_RING_ID then
        energyRingState.isEquipped = false
        return true
    end

    local prevId = energyRingState.previousRingId

    if prevId and prevId > 0 then
        -- Przywróć poprzedni pierścień jeśli jest dostępny w kontenerach
        for i = 0, 15 do
            local container = g_game.getContainer(i)
            if container then
                for slot = 0, container:getCapacity() - 1 do
                    local item = container:getItem(slot)
                    if item and item:getId() == prevId then
                        g_game.move(item, {x = 65535, y = SlotFinger, z = 0}, 1)
                        energyRingState.lastSwitchTime  = getCurrentTimeMs()
                        energyRingState.isEquipped      = false
                        energyRingState.previousRingId  = nil
                        return true
                    end
                end
            end
        end
    end

    -- Brak poprzedniego pierścienia – po prostu zdejmij Energy Ring do plecaka
    if g_game.equipItemId then
        pcall(function() g_game.equipItemId(0, SlotFinger) end)
    end
    energyRingState.lastSwitchTime  = getCurrentTimeMs()
    energyRingState.isEquipped      = false
    energyRingState.previousRingId  = nil
    return true
end

-- ──────────────────────────────────────────────────────────
-- Panel UI konfiguracyjny
-- ──────────────────────────────────────────────────────────
setDefaultTab("Main")
UI.Separator()
UI.Label("Energy Ring – Paladin")

local cfgEquipHp = UI.SpinBox(
    "Załóż ring poniżej HP%",
    storage.energyRing and storage.energyRing.equipHp or DEFAULT_HP_EQUIP,
    1, 99,
    function(value)
        storage.energyRing = storage.energyRing or {}
        storage.energyRing.equipHp = value
    end
)

local cfgUnequipHp = UI.SpinBox(
    "Zdejmij ring powyżej HP%",
    storage.energyRing and storage.energyRing.unequipHp or DEFAULT_HP_UNEQUIP,
    1, 99,
    function(value)
        storage.energyRing = storage.energyRing or {}
        storage.energyRing.unequipHp = value
    end
)

local cfgOnlyInCombat = UI.CheckBox(
    "Tylko w walce",
    storage.energyRing and storage.energyRing.onlyInCombat or false,
    function(value)
        storage.energyRing = storage.energyRing or {}
        storage.energyRing.onlyInCombat = value
    end
)

local cfgSaveRing = UI.CheckBox(
    "Przywracaj poprzedni pierścień",
    (storage.energyRing and storage.energyRing.saveRing) ~= false,
    function(value)
        storage.energyRing = storage.energyRing or {}
        storage.energyRing.saveRing = value
    end
)

UI.Separator()

-- ──────────────────────────────────────────────────────────
-- Główne makro – sprawdza warunki i przełącza pierścień
-- (dynamika identyczna jak Might Ring)
-- ──────────────────────────────────────────────────────────
macro(CHECK_INTERVAL_MS, "Energy Ring – Paladin", function()
    -- Pobierz aktualne progi z konfiguracji (lub wartości domyślne)
    local equipThreshold   = (storage.energyRing and storage.energyRing.equipHp)   or DEFAULT_HP_EQUIP
    local unequipThreshold = (storage.energyRing and storage.energyRing.unequipHp) or DEFAULT_HP_UNEQUIP
    local onlyInCombat     = (storage.energyRing and storage.energyRing.onlyInCombat) or false
    -- saveRing defaults to true; only false when explicitly set to false
    local saveRing         = (storage.energyRing and storage.energyRing.saveRing) ~= false

    -- Upewnij się, że próg unequip >= equip + 5 (unikamy oscylacji)
    if unequipThreshold <= equipThreshold then
        if g_logger then
            g_logger.warning(string.format(
                "[EnergyRing] Próg zdejmowania (%d%%) <= progu zakładania (%d%%) – korygowanie do %d%%",
                unequipThreshold, equipThreshold, equipThreshold + 5
            ))
        end
        unequipThreshold = equipThreshold + 5
    end

    local hp = hppercent()

    -- Warunek opcjonalny: tylko w walce
    if onlyInCombat and not g_game.isAttacking() then
        -- Jeśli wyszliśmy z walki a ring jest założony – zdejmij
        if energyRingState.isEquipped then
            unequipEnergyRing()
        end
        return
    end

    -- ZAKŁADANIE: HP poniżej progu dolnego
    if hp <= equipThreshold then
        equipEnergyRing()
        return
    end

    -- ZDEJMOWANIE: HP powyżej progu górnego
    if hp >= unequipThreshold and energyRingState.isEquipped then
        if not saveRing then
            -- Jeśli użytkownik wyłączył przywracanie – wyczyść poprzedni ring
            energyRingState.previousRingId = nil
        end
        unequipEnergyRing()
    end
end)

-- ──────────────────────────────────────────────────────────
-- Makro diagnostyczne – informuje o stanie w logu bota
-- ──────────────────────────────────────────────────────────
macro(30000, "Energy Ring – Diagnostyka", function()
    local ring = getCurrentRing()
    local ringName = ring and ("ID=" .. ring:getId()) or "brak"
    local msg = string.format(
        "[EnergyRing] HP=%d%% | Slot: %s | Założony przez nas: %s | Łącznie założeń: %d",
        hppercent(),
        ringName,
        tostring(energyRingState.isEquipped),
        energyRingState.totalEquips
    )
    -- Wyślij informację do konsoli bota (nie na czat)
    if g_logger then
        g_logger.info(msg)
    end
end)
