# New assets: how to use them

All buildings line up with the bottom of their footprint diamond. Animated `_on` files have 4 frames in a row unless noted. Icons are 16x16.

## Update 1: Gear and tools
- **palette_outfit, palette_backpack, palette_tool:** 6 colors wide. Row 0 is what the existing player sheets use. A shader swaps those 6 colors for another row, so every player animation works with every combination and needs no new sheets.
  - palette_outfit: 0 normal, 1 patched coat, 2 work suit, 3 radiation suit
  - palette_backpack: 0 starting pack, 1 small, 2 medium, 3 large
  - palette_tool: 0 normal, 1 scrap, 2 iron, 3 steel (tool colors are only in the chop, mine and hammer sheets, so swap them only there; the mask shares one gray with them, which is fine)
- Icons: item_axe_*, item_pickaxe_* (scrap, iron, steel), item_patched_coat, item_work_suit, item_backpack_* (small, medium, large), item_cloth, icon_weight, status_worn

## Update 2: Dangerous places
- ruin_hospital, ruin_warehouse, ruin_lab: 3x3 tiles, 192x176. ruin_power_plant: 3x3, 192x208
- ground_radiation_1, _2: 64x32 ground tiles. sign_radiation: 1x1, 64x64
- old_pump_broken (1 frame) and old_pump_on: 1x1, 64x64
- Icons: item_radiation_suit, item_detector, item_rad_pills, item_bandage, icon_radiation

## Update 3: Vehicles
- 8 columns are directions, clockwise on screen from right. The center of the vehicle on the ground is 34 px above the bottom of the frame.
  - vehicle_quad: 80x80. Rows: empty, ridden, wreck
  - vehicle_pickup: 112x96. Rows: normal, loaded, wreck
  - vehicle_truck: 144x128. Rows: normal, wreck
  - vehicle_auto_truck: 144x128. One row
- garage_on, garage_off: 3x3, 192x176, one frame each. loading_dock: 2x2, 128x128
- Icons: item_engine, item_vehicle_battery, item_wheel, item_fuel_tank, item_body_panel

## Update 4: Kitchen, medicine and smart factories
- kitchen_on, kitchen_off, chemistry_lab_on, chemistry_lab_off: 2x2, 128x128
- filter_splitter: 1x1, 4 frames of 64x48, like the normal splitter
- sensor_on, sensor_off: 1x1, 64x64, one frame each
- Icons: item_meal, item_chemicals, item_medkit
