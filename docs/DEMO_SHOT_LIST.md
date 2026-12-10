# 60 second demo: shot list

Record at 1280x800 with Godot's Movie Maker or any screen recorder. Every shot works offline in Replay mode. The autoplay tours (`godot -- --autoplay` for the chat, `godot res://demo/shop/shop_demo.tscn -- --autoplay` for the shop) play the same steps hands free if you want a clean take.

| Time | Shot | On screen | Voice over or caption |
| --- | --- | --- | --- |
| 0:00 to 0:05 | Title | Godot editor with the project open, `addons/openui` in the FileSystem dock, then press Play. | "OpenUI for Godot: an LLM writes the UI, Godot draws it natively." |
| 0:05 to 0:17 | Streaming dashboard | Chat demo. Turn on **Show OpenUI Lang**, click **Show me a sales dashboard**. KPIs, bar chart, donut and table appear while the source streams on the right. | "Every chunk is parsed again, the same way lang-core does it. Nodes are reused, so it builds live instead of popping in at the end." |
| 0:17 to 0:27 | Forms and actions | Click **Help me plan a trip**. Press **Build itinerary** with the destination empty: the validation error shows. Type Kyoto, press again: the itinerary streams in, built from the form values. | "Forms, validation and actions work like the React library. The form values go back to the model as the next message." |
| 0:27 to 0:33 | Reactive state | Click **Show the potion shop counter**, move the slider, press **Buy**. Then flip **Light theme**. | "$state updates without a model call, and themes are one .tres you can swap." |
| 0:33 to 0:50 | In game NPC | Click **Visit the shopkeeper demo**. Mira greets you, the table fills from the game. Pick Iron Sword, press **Buy**: gold drops, a sword leaves the shelf, your bag fills. Press **Haggle**, slide to 16 (refused), then 21 (deal). | "Her dialogue box is OpenUI. Query and Mutation call real game tools, so the model can sell you a sword." |
| 0:50 to 0:56 | Code quality | Terminal: `godot --headless -s tests/run_tests.gd`, ending on the green summary line. Cut to the README coverage table. | "82 components, parser checked against lang-core on every prefix of every fixture." |
| 0:56 to 1:00 | Close | README top with the GIF and the install line. | "Copy addons/openui, enable the plugin, done. Link below." |

Tips

- Live mode: choose **Live**, paste a Nebius key in the sidebar (it is never saved), and ask for anything. Keep one live take as a bonus clip if the model behaves.
- Keep the mouse still while streaming so the build up reads clearly.
