# Development log

## 2026-11-29

**What changed.** The Drivers tab can now show a driver library: family, generation, whether a model is already on disk, how big it is, and when it was downloaded. You can filter that list and open **My library** without downloading a vendor catalog.

**Why.** The long-term goal is to keep a large driver collection and download only the models a build still needs. This first step makes the current model list show what is already stored and makes it practical to narrow a few thousand models down to the ones you want.

**Files.** New library code is in `FFUDevelopment/FFU.Common/FFU.Common.Drivers.Library.psm1` and `FFUDevelopment/FFUUI.Core/FFUUI.Core.Drivers.Library.psm1`. The Drivers window layout, the model list, and the existing Get Models, Import, and Download Selected actions call into that code. Tests are in `FFUDevelopment/Tests/FFU.Common.Drivers.Library.Tests.ps1`. The Drivers page in the docs is updated. `BuildFFUVM.ps1` and the `Drivers.json` file format are unchanged.

**In plain language.** Each model row now says which product family it belongs to. Dell's own catalog supplies that family. HP, Lenovo, and Surface families are read from the model name, and anything unrecognized is labeled Other. Generation is shown only when the name already contains it, for example G11, Gen 5, or 7th Edition. The list does not guess a model year. Downloaded tells you whether the drivers are not downloaded, stored as a folder, or stored as a compressed WIM, plus the size and date. Filters for make, family, generation, downloaded, selected rows, and the name box all apply together. Clear filters puts those filters back to All and does not uncheck models. My library shows what is already in the Drivers folder, including a partial download, without asking the vendor sites for a catalog. Reading that folder happens in the background and reuses saved sizes, so a very large driver folder should not lock the window. After Download Selected finishes, those columns refresh. Save Drivers.json and Import Drivers.json still write and read the same file as before.
