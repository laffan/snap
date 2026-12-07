# Snap

A minimalist iOS camera. Black screen, square frame, one button.

Every photo is 1:1, and every photo is graded through a single built-in film
look before it reaches the camera roll — what you see in the viewfinder is
what gets saved.

## Requirements

- Xcode 16 or later
- iOS 17 or later, on a real device (the simulator has no camera)

## Running it

Open `Snap.xcodeproj`, set your own team under **Signing & Capabilities**,
and run.

The bundle identifier is `com.laffan.snapsquarecamera`. Apple requires it to
be globally unique, so if it ever collides with something already registered,
change `PRODUCT_BUNDLE_IDENTIFIER` in both the Debug and Release
configurations. Anything under a reverse-DNS prefix you control works;
`com.example.*` does not, as Apple will not register it to anyone.

## How it works

The preview is not `AVCaptureVideoPreviewLayer`. A preview layer shows the raw
sensor feed, which would mean composing against one image and saving another.
Instead `AVCaptureVideoDataOutput` hands each frame to Core Image, the look is
applied, and the result is drawn into an `MTKView`. Stills come from
`AVCapturePhotoOutput` and go through the same crop and the same look at full
resolution.

| File | Role |
| --- | --- |
| `Look/PositiveFilmProfile.swift` | The look, written in Lightroom slider units. **Edit this to change the defaults.** |
| `Look/SubProfile.swift` | Indoor, Night and Infrared, laid over the look rather than into it |
| `Look/PositiveFilmFilter.swift` | Bakes the profile into a 3D LUT and applies the Core Image chain |
| `Look/LookModel.swift` | Holds the live profile and keeps a baked filter in step with it |
| `Look/ColorMath.swift` | HSV conversion, tone curves, black point, vibrance |
| `Camera/CameraModel.swift` | Capture session, shutter, save |
| `Camera/CIImage+Square.swift` | The centred 1:1 crop shared by preview and capture |
| `Camera/PhotoEncoder.swift` | JPEG encoding, and the settings embedded in EXIF |
| `Camera/RAWDeveloper.swift` | Demosaics RAW with Apple's processing switched off |
| `Camera/CaptureBuffer.swift` | The frames taken faster than they can be developed |
| `Camera/LongExposure.swift` | A long exposure in as many frames as fit in it, and how they are exposed |
| `Camera/BayerStack.swift` | Those frames added up, photosite by photosite |
| `Camera/DNGRaw.swift` | The sensor image inside a DNG, read back and replaced |
| `Camera/LosslessJPEG.swift` | The lossless JPEG Apple writes a negative's tiles in |
| `Camera/DoubleExposure.swift` | Two negatives on one frame, added the way film adds them |
| `Library/ShotStore.swift` | Every shot on disk |
| `Library/SnapshotStore.swift` | The frames the app leaves behind when it goes away |
| `Views/FilmStrip.swift` | The app's own roll along the bottom edge |
| `Views/ShotGrid.swift` | The same roll as a wall, and the frames picked off it |
| `Views/RollGridView.swift` | The wall itself: its squares, and the swipe, hold and pinch it answers to |
| `Library/ThumbnailCache.swift` | Every square a frame is drawn in, decoded once and kept |
| `Views/QuarterTurned.swift` | The block under the frame, turned with the phone |
| `Views/CaptionField.swift` | The line under a frame being reviewed |
| `Views/ShotThumbnail.swift` | One frame as a square, in the roll and in the favourites |
| `Views/ActionBar.swift` | The one row of buttons, and the handle that resizes the panel |
| `Views/DevelopPanel.swift` | The develop editor: histogram, tools, and what each tool holds |
| `Views/DevelopControls.swift` | The develop slider and section heading, and the touch handling under them |
| `Views/ToneCurveEditor.swift` | The point curve, drawn and dragged by hand |
| `Views/ColorWheel.swift` | One colour-grading wheel |
| `Views/HistogramView.swift` | The histogram read off whatever the viewer is showing |
| `Look/Grade.swift` | The per-pixel grade that is baked into the look's LUT |
| `Look/ToneCurve.swift` | Point curves, the region curve and the colour-grading wheels as data |
| `Views/LoupeView.swift` | The frame at 100%, under a finger |
| `Views/FavoritesList.swift` | The kept frames, and the heart that opens them |
| `Library/BackupFolder.swift` | The folder the user picked, and how the app gets back into it |
| `Library/FavoritesBackup.swift` | Keeping every kept frame's files in that folder |
| `Views/BackupStatusLine.swift` | What that folder has of a frame, under its caption |
| `Views/SnapshotGrid.swift` | The background snapshots, and the starburst that opens them |
| `Library/ShotInfo.swift` | When, where and on what a frame was taken, read back out of it |
| `Camera/LocationTagger.swift` | The coordinate AVFoundation never writes |
| `Views/PreviewRenderer.swift` | Draws graded frames into Metal |
| `Views/HardwareShutter.swift` | The volume buttons, on the same shutter the finger has |
| `LaunchRoute.swift` | The one URL the app answers to, and what it means |
| `Views/StreetPad.swift` | The Phone app's keypad, with a camera behind it |
| `Camera/StreetPadSession.swift` | What a dialled number means, the run of frames it starts, and the level guide |

## Which way up

The interface is portrait-only and stays that way. The preview is pinned
upright to the screen, so turning the phone turns what is in the frame — which
is what a viewfinder that doesn't rotate looks like, and it isn't going to
change.

**What is under the frame turns with the phone.** The two blocks of the screen
stay where they are — the square at the top, the controls below it — and
everything in the lower one is turned as one piece to read the right way up:
the rows that describe the frame, the shutter and its row, the bar, the roll,
the sliders. Nothing in it is rearranged for landscape. The block keeps its
place and its size on the screen, and what is inside is laid out as if that
space were turned a quarter, width for height, and then rotated into it; it is
the portrait layout, read sideways. This is a first look rather than a
landscape design, and it is the simplest one there is to look at.

It turns by the same reading the photograph is turned by, below — the rotation
coordinator, which follows gravity — so it works with Portrait Orientation Lock
on, where `UIDevice.orientation` stays in portrait. Face-up, face-down and
upside-down keep the last turn. Gestures inside the block are answered in the
block's own turned coordinates, so a drag along the roll is a drag along the
roll whichever way it lies on the screen; the panel's handle, which measures on
the screen because it is carried by what it resizes, turns its reading back
into the block's. The sheets over the camera, the context menus, the keyboard
and StreetPad stay portrait.

**The photograph is not pinned.** The photo output's rotation is read at the
moment the shutter is pressed, off gravity rather than off the interface, so a
frame taken with the phone on its side arrives in the camera roll the right way
up. This is the one place where what you see is not quite what you get, and it
is the one worth the exception: a viewfinder that leans is a viewfinder, and a
photograph that has to be turned in Photos afterwards is a photograph somebody
has to fix.

It is read rather than remembered. `AVCaptureDevice.RotationCoordinator` gives
`videoRotationAngleForHorizonLevelCapture`, which is a reading of where the
phone is now — asked on the press and applied to the connection immediately
before it, since a stale one would be worse than never having asked.
`UIDevice.orientation` would have been the other way to ask, and it answers
`faceUp` and `faceDown`, which are not angles a camera can use; the coordinator
holds the last real reading through both.

Nothing is reframed by this. The square is the *centred* square, and a centred
square is the same square after a quarter turn — the frame is turned, not
recomposed, and the edges of what you saw are the edges of what you get.

### The negative turns by tag rather than by pixel

A DNG holds undemosaiced sensor data, so there is no rotating one: what it
carries is an orientation tag, and the development reads it. That happens
already — `RAWDeveloper` has always taken the file's own orientation and handed
it to `CIRAWFilter` — which is why a negative shot sideways and re-developed
months later comes out the same way up as the JPEG taken beside it.

The square written into the DNG's `DefaultCropOrigin`/`DefaultCropSize` is in
sensor coordinates, which don't move when the tag changes. The crop that goes
in the XMP instead is in Camera Raw's own terms — fractions of the frame *as
displayed* — and swaps its axes on a quarter turn, which it already did.

### The frames left behind

A background snapshot comes off the preview rather than off the sensor, and the
preview is pinned. So it is turned by the difference between the two angles,
which for a phone held in portrait is no turn at all. The **JPG** button beside
the shutter is a real capture and is turned the way the shutter's frames are,
by its orientation tag. (It replaced **PS**, which saved the preview frame and
was turned the same way the snapshots are.)

## RAW

With **Capture RAW** on, Snap asks the sensor for Bayer RAW and develops it
itself through `CIRAWFilter`, with Apple's cosmetic processing switched off —
luminance and colour noise reduction, sharpening, detail enhancement, contrast,
moiré reduction, local tone mapping and gamut mapping all set to zero. The look
is then applied to *that*, rather than to a JPEG Apple has already finished.

Bayer rather than Apple ProRAW on purpose: ProRAW arrives demosaiced and
already carrying Apple's rendering, which is the thing being stepped around.

Worth being clear about what RAW can and can't mean here. A DNG holds
undemosaiced sensor data, so there is no way to write a grade *into* one — the
look would have to survive being re-mosaiced, which throws away most of what it
did. So the grade moves to the other end of the pipeline instead: the sensor
data is developed here, graded here, and written out as JPEG.

The DNG is kept in the app's store next to the JPEG, where the roll can share
it.

### The negative opens cropped and graded

A `.xmp` sidecar is written beside every DNG carrying Camera Raw settings, so
the negative opens in Lightroom already square and already wearing the look.

This is the payoff for keeping the profile in Lightroom slider units from the
start: `crs:` properties take those numbers directly. Contrast 28 becomes
`crs:Contrast2012="28"`, the Green band's teal shift becomes
`crs:HueAdjustmentGreen="35"`, the blue primary becomes `crs:BlueHue` and
`crs:BlueSaturation`. Only a few stages need converting — the look's S-curve,
the RGB point curve and the black lift are sampled together into
`crs:ToneCurvePV2012` control points, each channel's point curve goes into its
own `ToneCurvePV2012Red`, `Green` or `Blue`, and the square becomes the
`crs:Crop*` fractions, with Straighten as `crs:CropAngle`.

The names line up with Lightroom's panels, but the arithmetic under each slider
is this app's own, so a negative opens close to the JPEG rather than identical
to it — most of all for the newer tools: colour grading, the region curve,
dehaze, texture, grain, the vignette and the perspective corrections.

**Share RAW sends the DNG and its sidecar together.** Apart they mean nothing;
Adobe finds the sidecar by matching base names in the same folder.

Snap still tries to write the square into the DNG itself first, by narrowing
its `DefaultCropOrigin`/`DefaultCropSize` — that holds in every converter, not
just Adobe's, and no pixel moves. Whether iOS will author a DNG container is
not something to assume, so the write is attempted and the *outcome* reported
in the RAW section of the develop panel. When it fails, the crop rides in the
sidecar instead and the two never both apply, which would otherwise crop twice.

What the sidecar cannot do is reach a reader that doesn't look for one. Apple
Photos and Preview show the full frame, and Lightroom mobile expects settings
embedded in the DNG rather than beside it. Lightroom Classic, Camera Raw,
Bridge and Capture One all read it; in Classic, *Metadata ▸ Read Metadata from
File* forces the issue if an import misses it.

The rendering will be close but not identical to the JPEG — same slider values,
but Adobe's demosaic, camera profile and slider implementations are their own. Only the graded JPEG goes to the camera
roll. Attaching the negative to the camera-roll asset as an alternate resource
would be the tidier arrangement, but `PHAssetCreationRequest` will not accept a
RAW alternate as raw bytes — it returns `PHPhotosError.invalidResource` — and
writing a second copy of tens of megabytes per shot to work around that isn't
worth it. **A DNG runs to tens of megabytes, so with RAW on the store grows
quickly; Delete on a thumbnail is how to reclaim it.**

### The one control that isn't zeroed

**Apple Tone Curve** maps onto `CIRAWFilter.boostAmount`, and it defaults to 0
— the fullest bypass the API offers, giving a linear response to the scene.

That has a visible consequence: the live preview is fed by
`AVCaptureVideoDataOutput`, which has no RAW equivalent, so the preview always
shows Apple-processed frames. At a boost of 0 a RAW capture therefore starts
flatter than what the preview showed. Raising the slider trades bypass for
agreement with the preview; 100 is Apple's own rendering. Everything else on
the list above stays off regardless.

### The shutter waits for the sensor, not the darkroom

A RAW frame is off the sensor in a fraction of a second, and then takes
several more to become a photograph: demosaiced, graded and encoded at full
resolution, its negative squared and rewritten, the lot stored and handed to
the camera roll. The shutter used to wait for all of that, which put several
seconds between any two photographs whether or not anything was in the way.
It waits only for the sensor now. The negative is written to
`Documents/Pending` the moment it arrives, the shutter is free again, and the
frames behind it are developed one at a time, oldest first, while you carry on
shooting. What comes out is the same file it always was — the same code
develops it, only later.

**Ten can be waiting.** With ten undeveloped, the shutter dims the way it used
to after every press, and comes back as soon as the oldest of them lands — a
buffer, the way a camera has one. They are developed one at a time because
developing is GPU work: two at once would not finish sooner, and would hold two
full-resolution frames in memory instead of one. The buffer's renders ask for a
lower priority than the preview's, so the viewfinder comes first while the
buffer empties behind it.

**In the roll, a frame being developed is a square with a ring in it**, in the
place its thumbnail is going to take, and it turns into the thumbnail when it
lands. The ring is an estimate rather than a report: a full-resolution
development says nothing about itself until it is finished, so the ring fills
over however long the last few frames took, stops just short of full, and waits
there for the photograph. A frame still waiting its turn shows the ring empty.
There is nothing to tap or hold on one — no photograph exists yet to open, keep,
share or delete — and nothing else on the screen says the buffer is in use: the
roll is where photographs appear, so it is where one that hasn't yet is shown.
The wall, the viewer and a swipe along the roll find a frame once it has landed
and not before.

**Only the shutter goes through it** — the ring, either volume button, and
StreetPad, in long and double exposures as well as single frames. A double
exposure arrives as two negatives, added together when its turn comes; a long
exposure has its place in the roll kept from the moment its last frame is
taken, and is filled once its frames are added up. The **JPG** button's frames
go through the same buffer, as processed JPEGs rather than negatives. The develop panel's **CAPTURE**, **Save Settings**
and **Capture Version** are made start to finish while you wait, as they always
were, and they wait for the buffer to be empty before they start, for the same
reason the buffer develops one frame at a time.

**The negatives are on disk rather than in memory**, because a phone goes into
a pocket with frames still waiting — that is how a burst ends, not an accident.
Ten negatives of tens of megabytes held in memory by an app in the background
is what iOS ends apps for; ten files are not. The GPU is out of reach in the
background too (see [Why it is done in two halves](#why-it-is-done-in-two-halves)),
so the buffer stops when the camera stops and starts again once the camera is
back. A frame caught halfway is developed again from the beginning rather than
trusted, since a render cut off by the app leaving may come back black. If the
app is ended outright, whatever is in the folder is developed after the next
launch — once the camera is up, so a leftover frame never slows a camera reached
in a hurry.

Each frame belongs to the moment it was taken rather than the moment it landed.
Its place in the roll and the date in its backup file's name are the press, and
its coordinate is read as it comes off the sensor: a frame developed a minute
later on a walk would otherwise be placed a street away. Landing is cheap on
the screen, too. The store used to read every sidecar back in after every write
— once as a frame landed and again when the camera roll named it — which went
unnoticed one photograph at a time and would be a hitch in the viewfinder every
few seconds while the buffer empties. A frame that lands is now put into the
list in its place.

## Long exposure

**The hourglass** turns the shutter into a long one. It is at the right of the
row above the shutter — see [The row above the shutter](#the-row-above-the-shutter)
— and while it is lit, the wheel beside the frame stops being exposure
compensation and becomes how long the shutter stays open: two seconds to
thirty, a click a second, a number every five. Double-tapping it puts it back
to ten.

**The shutter shows the exposure as it is taken.** While the hourglass is lit,
its ring is cut into one grey segment for every second on the dial, ten for ten
seconds and thirty for thirty, with the same breaks between them as between the
halves of a double exposure — or a third of a segment, where thirty of them
don't leave room for that. Press, and the disc inside goes grey, with the
seconds left in it, and the segments fill white one at a time, clockwise from
the top, each across its own second. It is the one control the eye is
on at the moment of taking a photograph, and the one that can't be pressed again
until the exposure is in, so it is where both of those things are said: a grey
disc already looks like a button that isn't there to be pressed. The ring is
drawn from when the exposure opened and how long it lasts, frame by frame, so
each segment fills smoothly rather than appearing whole at the end of its
second.

### The shutter comes back when the last frame is in

**Not when the photograph is made.** The shutter is busy for the time on the
dial, since that is the sensor exposing and nothing else could use it — and
then it comes back, the way it does after any frame. The frame's ring is in the
roll at that moment, and the last frames are added up, the sum merged and the
negative written behind the shooting, to be developed like any other (see [The
shutter waits for the sensor, not the darkroom](#the-shutter-waits-for-the-sensor-not-the-darkroom)).
It used to wait for all of that: the shutter stayed dim at the end of the count
while the last frames were read and the file was written, with nothing to say
why, which from the outside is indistinguishable from the app hanging.

Adding frames up is the CPU's work rather than the GPU's, so unlike developing
it can carry on if the app goes to the background straight after. The exposure
goes back to the pins or the camera at the same moment the shutter does.

### Why it is many frames

iOS will not hold a shutter open for longer than the active format's
`maxExposureDuration`, which on a recent iPhone is about a second and on an
older one a third. Apple's own Night mode gets to ten or thirty seconds the same
way this does — a burst of shorter frames, put together — and is not open to
other apps. So ten seconds is ten one-second frames, back to back.

The gap between them is however long a RAW capture takes to turn round — a
fraction of a second, and how large a fraction depends on the phone — and the
light in it is lost. Adding each frame to the stack happens behind the shooting
rather than in front of it, so the time that takes isn't added to the gap. The
dial counts the time from the first frame opening, and another frame is taken
while most of it would still fit.

### What the frames are exposed at

Each frame is as long as the format allows, unless the shutter is pinned, in
which case it is the pinned shutter: every frame brings its own read noise, so
fewer, longer frames are cleaner. What the frames' ISO is depends on whether the
ISO is pinned, and it decides what the dial means.

**With an ISO pinned, the frames simply add up**, as a camera's shutter would.
Ten seconds at ISO 100 is ten times the light of one, and the meter has nothing
to say about it: the photograph is as bright as the time on the dial makes it,
which in a dark place is what a long exposure is for.

**Without one, the meter decides how bright the whole run comes out**, and each
frame is exposed for its share. The light the meter wants is taken as one
quantity — shutter times ISO, corrected by how far the meter says it is off —
and divided among the frames that will fit in the run, allowing a tenth of a
second between each. A dark street that auto had at 1/8 and ISO 2000, a stop
under, is five hundred ISO-seconds; ten seconds of one-second frames is about
nine of them, so each is taken at ISO 55, and the nine add up to the five
hundred. The sum is then scaled to land exactly where the meter wanted it, from
what each frame's own EXIF says it got, so a wrong guess about the gaps costs a
little noise rather than any brightness.

In bright light the share is below the sensor's base ISO. The frames then go to
base ISO, and shorter, never brighter than an ordinary photograph would be; the
sum comes out too bright and is scaled down, which is the average of the frames
— what the run can do in daylight without a neutral-density filter. In the
dark, past the top of the ISO range, the frames can't collect their share, and
the sum is scaled up to the meter's brightness, with the noise that brings.

Compensation is held at zero on the device while the hourglass is lit, and comes
back when it goes out. A compensation nobody can see on the screen is not one
anybody chose. The lens, macro and the hourglass itself hold still while an
exposure is open, and so do the priority modes' corrections: the frames are
added photosite by photosite, and a frame through other glass, or at another
exposure, is a different photograph.

When the run ends, the exposure goes back to the pins, or to the camera. With
the camera choosing, so does the video's frame rate: a one-second frame needs a
one-second video frame to fit in, Apple doesn't say the rate comes back by
itself, and a viewfinder left at a frame a second would make coming back to the
app look like waiting for it to start.

**The frames are added, not averaged.** They were averaged at first, which
sounds like the same thing and isn't. An average lands at one frame's
brightness: for a still scene that is indistinguishable from one long exposure,
but a headlight that clips to white in the one frame it crosses comes out of an
average of ten as a tenth of white, and the trail that should be the brightest
thing in the photograph is a smudge. Added — with each frame exposed for a
share, so that it doesn't clip before the sum would — it is as bright as the
light that made it. Stars, light painting and traffic all depend on that.

### Where they are added

Before anything else has happened to them. A negative is one number per
photosite — how much light reached it, plus the sensor's black level — and
adding frames there is adding light. It happens before demosaicing, white
balance or a tone curve has made a decision that adding afterwards would have to
undo. What comes out is the sum, scaled as above and put back on the scale the
frames were on, so it can go into a DNG as if the sensor had produced it — and
whatever passes the sensor's white level clips there, as it would on a sensor
that had been open the whole time. How much light each frame got is read back
out of its own EXIF, so a frame the system exposed differently from the plan is
counted for what it got. The
running total is one float per photosite, 48 MB whatever the number of frames,
and each frame is let go as soon as it has been added.

**Each frame is added as its own DNG holds it.** AVFoundation packages the
frame, `LosslessJPEG` reads its tiles back — Apple writes them in lossless JPEG
— on every core at once, and that frame's own black level comes off before it
goes in. It was added from the pixel buffer AVFoundation hands over beside the
DNG at first, which is cheaper, but on a phone the two hold different numbers,
and the DNG's are the ones its black and white levels describe and the ones the
merge is written back among. The buffer is still set against the DNG on the
first frame, for one line in the console that says how they differ — whether
the buffer is the DNG scaled and offset, or something no straight line takes
one to the other — and nothing is decided by it.

What is decided is whether the first frame reads back as something believable:
one tile is decoded, and its numbers have to stay inside the white level the
file itself states. A negative that doesn't — or one that isn't a Bayer DNG at
all — is kept as an ordinary photograph, and the reason is said. A frame later
in the run that can't be read ends the run there, with what has been added so
far.

Reading a frame takes a few hundredths of a second in a release build, on half
the phone's cores and at a lower priority than the screen — so the viewfinder
and a finger on it keep cores of their own. It used to take every core it could
get, which in a debug build was the whole phone for the better part of a second
a frame, and the interface stuttered for the length of the exposure. A debug
build — which is what Xcode runs on a phone by default — checks every
subscript and folds nothing in, and takes about ten times as long. That stays
behind the shooting for as long as it is shorter than a frame; past that, the
frames wait for it and the gaps between them grow. A release build is the one
to judge the gaps by.

### The negative it makes

The merge is written into the first frame's own DNG rather than into a new one.
ImageIO will not take new sensor data, and the rest of an iPhone negative — its
colour matrices, the lens corrections Apple keeps in its opcode lists, its noise
profile, the maker notes — is still true of the merge, and is exactly the part
nobody could be sure of writing again correctly. So the merged image goes in
uncompressed, as the same tiles in the same order, appended to the end of the
file with the tile table pointed at them. Apple's compressed tiles stay where
they were, referenced by nothing.

Four other things change. The raw-image digests are switched off rather than
left wrong, since a converter that checks them would call the file damaged.
`RawDataUniqueID` is new, so a converter's cache doesn't take the merge for the
first frame. `ExposureTime` is the time the run spans, in the DNG and in the
JPEG, which is what the frame's readout shows — **10s**, beside the frames'
own ISO. And the noise profile is rewritten for what adding did to the noise —
the shot noise follows the light, and every frame adds read noise of its own —
so a converter's noise reduction is set for the file it is actually given.

From there it is a negative like any other: the buffer develops it, the sliders
re-develop it, Share RAW sends it and Lightroom opens it. It is bigger than one,
at about 35 MB rather than ten, because of the uncompressed tiles. The preview
embedded in the DNG is still the first frame's, so whatever shows a DNG by its
embedded preview rather than by developing it shows one frame.

### What it doesn't do

**Hold the camera still.** The frames are added where they fall, with nothing
aligned, so this is for a tripod or a wall. Pressing the shutter shakes a phone
on a tripod, and the first frame opens almost at once. A volume button shakes it
less, and StreetPad's lead-in is a self-timer: `1#0#3` is one long exposure,
three seconds after the call button.

**Make daylight slow.** In bright light the meter's frames are short, and the
run still lasts the time on the dial but only collects light while a frame is
open. Water in sunlight comes out as an average of a few hundred moments rather
than as a smear. A neutral-density filter is the only thing that makes daylight
take a second, and there isn't one in software.

**Anything but the shutter.** The ring, either volume button and StreetPad take
long exposures. The **JPG** button and the develop panel's **CAPTURE** stay
single frames: the first is for being quick, and the second is made while you
wait.

## Double exposure

**The two squares after the hourglass** make the shutter's next two frames one
photograph. **The shutter's ring splits into two halves**, both grey. Press, and
the first frame is taken and held: the left half goes white, the squares fill
in, and the first frame stays on the viewfinder as a ghost while the second is
composed over it. Press again and the right half goes white — both are lit for a
moment, so the pair is seen to be complete — and then the ring is grey again,
ready for the next pair.

**The second press is an ordinary press.** The shutter is back as soon as the
second frame is off the sensor, the ghost goes, and the frame's ring is in the
roll. The two negatives go into the buffer together, as one frame with two
negatives on disk, and the buffer adds them as the first step of developing
them — in memory, every time a development starts, so a development cut short
begins again from the same two files rather than from a half-finished sum. It
used to add them in front of the shutter, which held the shutter, and the
ghost, for as long as two negatives took to read and write: long enough, in a
debug build, to look like the app had stopped.

### Added, the way film adds them

A frame of film exposed twice holds both lots of light, and a Bayer negative can
be made to do exactly the same: before demosaicing, each photosite is a number
for how much light reached it, so two negatives added photosite by photosite are
the one the sensor would have made had it been open for both. That is a sum —
a highlight in either exposure stays as bright as it was — which is why **each
exposure is taken a stop under what the wheel says**, the way two exposures on
film are: two halves of the light add up to the whole. The wheel goes on saying
the photograph's compensation, not the frames'. With both pins set compensation
moves nothing, so the frames are what was pinned, and the sum is the sum — set
them a stop under, as on film.

The sum is written into the first exposure's DNG, the way a long exposure's is
(see [The negative it makes](#the-negative-it-makes)), and keeps that DNG's
colour matrices and white balance. A frame shot under a lamp on top of one shot
in daylight is rendered the way one roll of film would render both. The look on
the sliders when the second is taken is the one it is developed with.

### The ghost

**What is over the viewfinder is the first frame as the viewfinder showed it**,
rendered once at the moment of the press, laid over every live frame by adding
the two in linear light — the way the negatives will be added. Both are a stop
under, so the sum on the screen is the photograph the second press will make,
rather than a ghost to be imagined into one. Since the viewfinder never turns,
the ghost lines up with it however the phone is held; the photograph takes the
first exposure's way up.

### What holds still, and what is kept

The lens and macro hold still while a first exposure waits: each of the phone's
lenses is a sensor of its own, and a negative off one can't be added to a
negative off another. Should two exposures refuse to add all the same, both are
kept as photographs of their own rather than either lost.

**Tapping the squares while the first exposure waits ends the double exposure,
and the first is kept** — as a photograph of its own, brought back up the stop it
was taken under. A frame nobody wanted is a swipe away in the roll; a frame that
was never kept is gone. Coming in from the lock screen does the same, since a
camera reached that way starts as the one you learned.

The first exposure waits in memory rather than on disk. It is one negative, and
the moments between two exposures are spent in the app with the camera up; if
iOS ends the app in between, the first exposure goes with it.

The ring, either volume button and StreetPad take double exposures, in pairs.
The **JPG** button and the develop panel's **CAPTURE** stay single frames. A
first exposure waiting for its second goes on waiting through a JPG.

## Every photo carries its settings

Captures are JPEG, and each one is written with the profile that made it in
the EXIF user comment (about 750 bytes of JSON, ~1% of what an EXIF block
holds), alongside the camera's own exposure and lens metadata. That happens on
every shot whether or not the develop editor was ever opened, so any file
leaving the app — camera roll, share sheet — describes itself.

The profile decodes leniently: a key that isn't in the JSON keeps its default
instead of failing the whole decode, so shots saved by an older build still
load after new knobs are added.

## The roll

Every capture is written twice: to the camera roll, and to the app's own store
in `Documents/Snaps` as a matched `<uuid>.jpg` and `<uuid>.json`. The strip
along the bottom edge reads the store, which is why it shows only frames Snap
took. It holds 20 at a time with **Load More** for the rest. A frame the
shutter has taken and not yet developed holds its place there as a square with
a ring in it — see [The shutter waits for the sensor, not the
darkroom](#the-shutter-waits-for-the-sensor-not-the-darkroom).

The strip is laid once, under the action bar, and goes wherever that bar goes —
the foot of the camera screen, or up under the frame with the sliders beneath
it. It used to be laid twice, once at the foot of the camera screen and once
inside the panel, which is what let the two disagree about where the bottom of
the screen was.

Below the frame sit the exposure column at the left, then black-and-white, the
shutter and **JPG** across the middle, the two round buttons equally far from
their own edge of the screen. The exposure compensation wheel sits at the right.
Under the shutter is a row of dots, one per lens, widening left to right
the way the lenses do and filled for the one in use. The exposure controls stand
in a column rather than a row to leave the middle of that row to the buttons.

**A small flower sits after the last dot**, in a cell of its own spaced as a
fourth lens would be, on a phone whose ultra wide can
autofocus closer than the wide — the iPhone 13 Pro onward, and the plain models
that gained it later. It is macro, and it is what Apple's macro is: the ultra
wide, with its autofocus held to the near range so it stops hunting out to the
horizon past a subject two centimetres away. Lit in the accent while it is on.
Tapping it again goes back to whichever lens was up before, and tapping any
dot — the ultra wide's included — ends it, since a lens chosen by hand is
wanted as it comes. Phones whose ultra wide is fixed focus don't draw it. The dots and the flower
are centred under the shutter as one row.

### The row above the shutter

**Above the shutter is one row of switches in two groups**, each lined up with
the round button below it. At the left, the sub-profiles — the house, the moon
and the leaf — with the house's left edge on the black-and-white disc's. They
change what the photograph looks like. At the right, the shutter's own modes —
an hourglass for [long exposure](#long-exposure) and two squares for [double
exposure](#double-exposure) — with the squares' right edge on JPG's. They change
how it is taken, and are there wherever the sensor gives Bayer RAW.

The glyphs are fourteen points apart in both groups, and each one's target
reaches seven points to either side of it, so the targets meet without the
glyphs being spread out to make room for them. The row is laid out as one span
between the two buttons' outer edges, pushed out by those seven points, so it
is the glyphs and not the targets around them that line up with the buttons.
The squares fill in while a first exposure waits; both versions of the glyph
are laid in at once, one hidden, so the switch keeps its width and the
hourglass beside it doesn't move.

The shutter's modes were in the lens row for a while, after the flower, which
put them among controls about glass. Long exposure and double exposure are one
or the other, lighting one puts the other out, and neither changes while a
frame is on the sensor.

The one thing Apple's version does that this doesn't is crop: the Camera app
trims the ultra wide down to the wide's field of view, so going macro doesn't
seem to change lens. Here a crop would be a zoom, which is on the list of
things deliberately not here, and it would have to follow the frame into its
negative, its DNG crop and its sidecar. The full ultra-wide square is what you
get, and at that distance the subject fills it anyway.

**The wheel is the camera's exposure compensation**, in thirds of a stop
across ±3, the way a camera's dial moves. It is drawn as the side of a dial
whose centre is just past the right edge of the screen: a slice of rim, a tick
per third, the whole stops numbered on it, and a fixed pointer at its middle
with the exact setting beside it. Dragging up or down turns it — up is more
light — clicking at each third, and it settles on the nearest one when you let
go. The pointer goes yellow while it is anything but zero. Double-tapping it
puts it back to zero, as double-tapping does for a slider. With long exposure
on it is the same wheel marked in seconds instead — see [Long
exposure](#long-exposure). It tells the meter
where to aim rather than darkening the picture afterwards: a third of a stop
under and the sensor takes in a third of a stop less light, in auto and in
either priority alike, since both steer by the meter. Apple records it in the
frame's EXIF as `ExposureBiasValue`.

It used to be the panel's Exposure slider reached a quicker way, and that is
what made it useless at the one thing compensation is for. Point the camera at
a scene with a patch of sunlit flowers burning out to white and step down: the
develop Exposure darkens a picture already taken, and a pixel that came off the
sensor as white has nothing behind it to darken into — the scene went down
around a white patch that stayed a white patch. Apple's Camera brings the
petals back because it changes what the sensor collects, and now so does this.

**The panel's Exposure slider is the other exposure**, a develop setting: it
re-applies when a negative is re-developed and travels to Lightroom as
`crs:Exposure2012`. The two are separate numbers on purpose. One decides what
light the photograph is made of, the other what is done with it afterwards, and
only the first can recover a highlight.

**On the slider, a stop moves the shadows a stop and the highlights much
less.** It used to be
`CIExposureAdjust`, a straight multiply in linear light, which is what a stop
means at a sensor and not what it means to a picture that has already been
rendered — and the preview is Apple's rendered video frame. Its white is the
top of a shoulder, not a measurement of the light, so multiplying it took white
down to 188/255 at one stop under, every tone down by the same ratio, and left
the frame looking like itself under a grey sheet.

Now the shoulder is unrolled, the stops applied, and the shoulder rolled back:
`shoulder(gain · shoulder⁻¹(x))`, in linear light, with `shoulder(s) = 5s /
(1 + 4s)`. At one stop under, shadows go down a full stop, mid grey 0.9, and
white only to 235/255 — the difference between the two ends grows rather than
shrinks, which is the contrast a camera keeps when it is told to expose darker.
Over, the highlights roll into white instead of piling up against it. Steps
still add (+1 then −1 is where you started), and the curve is never more than
1.6× steeper than what goes into it, so even five stops down doesn't band a sky.
It is a per-channel `CIColorCurves` ahead of the rest of the grade, in the same
place the multiply was. What it can't do is Apple's local tone mapping, which
treats each part of the frame differently; this is one curve for all of it.

Tap a thumbnail to open it in the viewer, where the shutter becomes an **X**
that returns to the live preview. The X is half the shutter's size, about as
big as **JPG** and the black-and-white disc beside it: the shutter is large
because it is aimed at without looking, and putting a photograph down is
neither urgent nor blind. The row holds the height of the mode column while the
camera is live and only the X's own while a frame is up, and the height it
hands back goes to the caption below it.

**Share** and **Delete** flank it, one either side, as plain glyphs rather than
rings so the X between them stays the one to aim at: the two things left to do
with a photograph you have just looked at and made your mind up about. Both are
also in the long-press menu on its thumbnail, along with Share RAW, which is the
one that needs a menu.

The camera controls go with the exposure wheel while a saved frame is up:
lens, mode and black-and-white all decide how the *next* photograph is taken,
and none of them applies to one that already exists. Long-press for **Add to
Favorites**, **Use Develop Settings** (puts that shot's settings back on the
sliders), **Share JPEG**, **Share RAW** (only when the capture was RAW), or
**Delete Image**.

Under the frame, the row that names what is being shown — **JPEG** or **RAW** —
gains a heart at its other end when the frame is one you kept. It used to sit in
the corner of the photograph; a photograph is worth more undisturbed than a
corner of it is worth as a label. Below that row, in the space the exposure
values hold open, the frame says when and where it was taken and on what — the
same four lines the develop panel opens with, described under [What the frame
is](#what-the-frame-is). Those rows set how the *next* photograph is exposed and
have nothing to say about one already taken, so the room is free.

**Below that is a line to write on.** Whatever is typed there becomes the
frame's caption, saved when the keyboard goes away — Return makes a second line,
and **Done** above the keys is what puts it down. It is the same caption the
naming sheet asks for after a titled capture: one line of text per photograph,
reachable two ways, the way Exposure is one setting reachable two ways.

The caption is written into the frame's own EXIF as well as into its sidecar,
into both of the fields readers call by that name — TIFF `ImageDescription`,
which is what most tools show, and IPTC `Caption-Abstract`, which is what Photos
and the Adobe applications read. No pixel is re-encoded to do it:
`CGImageDestinationCopyImageSource` carries the JPEG across as it stands and
rewrites only the metadata around it, so a caption can be edited as often as you
like without spending a generation of quality, and everything already in the
file — the look in the user comment, the exposure, the coordinate — comes back
with it. Clearing a caption removes the tags rather than writing an empty
string. The camera roll's copy was written at the moment of capture and doesn't
get it; the file in Snap's own store does, and that is the one **Share JPEG**
sends.

Typing hands the bottom of the screen to the keyboard, so the square gives up
the difference — the same trade the develop panel's handle makes — and the
frame, what it says about itself, and the words being written about it all stay
above the keys. It never gives up more than half: a caption is written about a
photograph, and the photograph has to still be there.

**Swipe the frame** left or right to move along the roll. Left carries it the
way the strip runs — newest at the left, older to the right — so a swipe goes
to the older frame and back again, and stops at each end rather than wrapping
round to the other one.

**The frame is held rather than swapped.** It follows the finger point for
point, with the frame either side of it laid alongside across a thin black gap,
the way frames sit on a strip of film — so pulling one away pulls the next one
in after it. Let go past a third of the way, or flick hard enough that it would
have got there, and the reel carries on to the next stop at the speed it was
let go; let go short and slow and it springs back. At either end of the roll
there is nothing to pull in, so the frame gives a quarter as much and comes
back: the stop is felt rather than hit. It used to be a cut — nothing moved
under the finger, and on lifting one photograph simply replaced the other —
which made the one gesture on this screen that is about *going somewhere* the
one that showed no going.

The neighbours are real frames, loaded as they are laid out, so the one that
arrives is already the photograph. Only the frame in the middle develops its
negative for the peek, since that is the expensive half and a neighbour never
needs it until it is the one in the middle. The swipe still has to be decidedly
sideways — its direction is settled by its first move — so a hold that wandered
peeks at the negative instead of turning the page, and a drag that starts
downward opens the loupe and never drags the frame along.

It works the same way over a negative loaded under the sliders, where it walks
only the frames that have a negative to develop — but there it is still a cut.
That negative is drawn into one Metal view from a development, and its
neighbours are negatives nobody has developed yet, so there is nothing to lay
beside it.

### The loupe

**Swipe the frame down** and it stops fitting the screen.

A square four hundred points across is a poor place to answer the one question
that decides whether a photograph is worth keeping, which is whether it is
sharp. Twelve megapixels drawn into four hundred points is a frame that always
looks sharp. So the loupe shows it at 100% instead — one pixel of the
photograph on one pixel of the screen — and **the finger is the cursor**:
press anywhere and that point comes to the middle of the square magnified,
and it follows the finger from there. Lifting off puts the whole frame back,
still in the loupe, ready for the next place to look.

It reads as a mode rather than a screen: **a light blue border** around the
frame, and a row of its own directly under it. Light blue rather than the
accent — the accent means a setting is switched on, and the loupe changes
nothing about the photograph. It is a way of looking at one.

That row is **Exit Loupe Mode** at the left, and **JPG** and **RAW** at the
right — the same pair the hold-to-peek offers everywhere else, as two buttons
rather than a gesture. All three are the same button in the same blue, because
they are the same kind of thing: what this mode can be told. The one that is up
is the filled one, and RAW dims for a frame with no negative behind it.

They are buttons because a swipe on the square would mean a finger over a
photograph being read had a second thing it could mean, and the cursor is what
that square is for. Buttons also *say* which of the two is up, which is why the
JPEG/RAW label in the row below goes away while this row is here: one question,
answered once.

It opens over either of the two screens where there is a photograph on display
rather than a viewfinder: a saved frame in the viewer, and a negative under the
sliders. Under the sliders the graded side is *made* rather than read — the
JPEG on disk is the frame as it was taken, and what is on screen there is the
frame as it is being developed, so the loupe develops and grades the negative
itself at loupe size. Move a slider under it and the still is remade, after a
pause long enough that a drag doesn't ask for a full-resolution development
forty times a second.

Nothing else on the screen is reachable while it is up: the loupe is opaque and
takes every touch, so the peek, the double tap that keeps a frame and the swipe
along the roll are all out of the way rather than underneath waiting to fire.
The volume buttons go back to being the volume, like anywhere else the shutter
isn't what is on screen.

**The strip follows.** Whatever is in the viewer is centred in the roll below
it — after a swipe, after a frame is opened out of the favourites or the grid,
after a negative is stepped under the sliders. The strip is the map of where you
are in the roll, and a map that stays where you left it is not one. It scrolls
rather than jumps, so which way you went is visible in the going, and it loads
another page first when the frame sits past the end of the one it is showing.

**Delete Image** deletes the photograph rather than only the app's copy of it:
the store's JPEG, its negative and its sidecar go, and so does the asset in the
camera roll that the same capture wrote. iOS puts its own confirmation in front
of that half, and declining it leaves the camera roll's copy standing. Frames
taken before the app started recording which asset it had created have only the
app's copy to remove.

**Deleting the frame you are looking at stays in the viewer**, with the next one
along the roll — the older one, the way a swipe reads — already up, or the one
before it when what went was the last. Clearing out is done a frame at a time,
look and decide and delete and look at the next, and being dropped back at the
live preview after every one of those meant tapping your way back into the roll
to carry on. Only an empty roll puts the camera back, since then there is
nothing left to look at.

Two kinds of frame are marked in the corner of their thumbnail: a dot for one
taken with **JPG** (or, from before it, **PS**), and a square for one made in the develop screen — a
re-developed negative, or a capture from the panel's own menu. Everything else
came off the shutter.

## The action bar

Under all of that, and directly above the roll, is the app's one row of
buttons, and it is split by what its halves are for. At the left, what the app
*is*: **Develop**, and the heart that opens the favourites. At the right, what
is on *screen*: four filled squares that show and hide the roll, and a starburst
for the frames the app left behind while it was away. Neither of the two on the
right changes anything — they only decide what you are looking at — which is why
they keep to their own end.

The bar and the roll are attached. Tapping **Develop** lifts the pair to just
under the frame and fills in the sliders beneath them, while everything to do
with taking a photograph — the shutter, the modes, the lens dots, the caption —
leaves upward and slides in behind the frame. Tapping it again puts it all back:
it is one switch, in one place, and it reads as lit while the sliders are open.
A chevron after the word says which way the panel will go when it is pressed:
up while it is closed, and down, with the word underlined, while it is open. It
is there in both states so the bar is the same width either way and the heart
beside it never moves.

**Develop turns red whenever something has been changed in the panel**, on the
camera screen as well as in the panel, so a photograph isn't taken in a
developed look nobody remembered leaving on. Black and white and the
sub-profiles don't light it: each has its own control on the camera screen
that already shows whether it is on, and black and white is kept across
launches, which would leave Develop red for good for anybody who shoots that
way. A slider that a sub-profile holds does count once it has been moved by
hand. Reset's test stays the wider one, since Reset puts all of it back.

There was a **Done** beside Reset that did exactly that, which made one switch
look like two — and between a word that appears at the far end of the bar only
while the panel is open and one that sits in the same place whichever screen you
are on, the second is the one worth keeping.

**Reset** fades in past the starburst on the way up, along with a drag handle at
the bar's centre, around buttons that were already there and don't move. Nothing
else arrives: what the panel can do lives in the panel, at the foot of the
sliders it belongs to, and the capture is a button of its own under the frame.

**Reset goes back to how the frame under the sliders was captured**, or, over
the live camera, to the look the app ships with. **It goes red, and grows a red
border, the moment the look stops being that** — and stays grey while it is,
since there is then nothing to undo. Everything counts: a slider, a sub-profile,
black and white, a setting taken back off the house or the moon by hand. Red because this is the one button
in the app that throws work away, and the ring is what makes it read as a button
worth being careful with rather than as a word that has gone a different colour.
It is also the shortest answer to *am I looking at the built-in look or at
something I made*, without opening the panel and reading forty rows.

This was two bars: Develop and the heart centred under the shutter on the
camera screen, and the same two left-aligned in the panel's header once it
opened, with the roll laid separately under each. The same two buttons in two
arrangements read as two different pairs, and a bar that is in one place is
easier to learn than a bar that is in two.

The four filled squares drop the roll out from under the bar and bring it back.
With the panel open that is another two inches of sliders; with it closed it is
a frame with nothing under it but the shutter. It dims rather than lighting in
the accent when the roll is down: the one colour this interface has is spent on
settings that change the photograph, and whether the roll is showing is not one
of them.

**Holding them opens the whole roll as a wall.** Four squares are already a
picture of a grid, so a grid is what holding them gets you: the same frames the
line under the bar is showing, laid out as a page rather than a line — three
across to begin with, newest first, wearing the same corner marks. Tapping one
opens it in the viewer, and the strip underneath scrolls to it; with the
develop panel up it loads under the sliders instead, the way a frame chosen
from the favourites does. Double-tapping keeps it, as double-tapping a frame
does anywhere else.

**Holding a square shows the frame whole**, over the wall and the bar above it,
for as long as the finger stays down; letting go puts the wall back. It is the
look you would otherwise open the viewer for and then close again, which is
most of reviewing a roll. It comes up at once in whatever size the wall already
had decoded and sharpens a moment later. It used to open a menu — keep, share,
delete — which is now the bar's while picking: the share button there offers
**Share JPEG** and, when any of what is ticked was RAW, **Share RAW**.

**Pinching resizes it**, as in Photos: spread two fingers and the squares grow
and fewer fit across, pinch and they shrink and more do. The wall follows the
fingers rather than jumping, and settles on one, two, three, five or seven
across when they lift — the nearest, or the one a quick pinch was heading for.
The square under the fingers stays under them. One across is the closest look
the wall gives without leaving it; seven is a month on a screen. Whichever it
was left at is what it opens at next time.

**Select** at the top left turns the wall into checkboxes, and what is ticked
can be shared or deleted together. A tick lands as the finger lifts — there is
no second tap to wait for while picking. **A drag that starts sideways on a
square ticks as it goes**, the way it does in Photos: everything from where it
started to where the finger is, in the order the wall reads, so running down
the side of the wall takes whole rows. It unticks instead if the first square
was already ticked, and squares the finger passes back over go back to how they
were. Near the top or bottom edge the wall scrolls under it, faster the closer
the finger gets. A drag that starts up or down scrolls, as always. While it is up, the title that counts what is
ticked is a dropdown — **Select All**, **Select Today's**, **Select Date…**,
**Deselect All** — so an afternoon's frames are one tap rather than forty.
**Select Date…** lists every day the roll has frames from, newest first, with
how many beside each; picking one ticks that day's frames in place of whatever
was ticked and scrolls the wall to the first of them, since a day chosen from a
list may be a long way down it. Deleting several asks first and says how
many, and the camera roll is asked for the lot in one go — iOS puts its
confirmation in front of each request, and a dozen frames should be one question
rather than a dozen. The wall stays in select mode with nothing ticked
afterwards, since clearing out is rarely one pass.

It is built the way the snapshots are, since it is the same shape of screen and
the two shouldn't read as two ideas. The one thing it doesn't borrow is
**Clear**: emptying a wall of accidents is housekeeping, and emptying a roll of
photographs is not something to leave one tap away.

**The wall is a UIKit collection view**, and it used to be a SwiftUI
`LazyVGrid` that lagged — badly enough that a tap could take most of a second
to land. Every square decoded its frame from the full-resolution JPEG each time
it came into view and threw it away when it left; ticking one re-evaluated the
whole wall, asking the disk after each square's negative on the way; and the
single tap waited on SwiftUI's double tap to fail before doing anything. A
collection view reuses its cells, redraws a tick by changing one cell, and
answers a tap as the finger lifts. While the wall, the favourites or the
snapshots are up the live preview also stops drawing, since there is nothing
to see it through; frames keep arriving, so the background snapshot
still has the latest, and the newest is drawn the moment the screen is
uncovered.

**Thumbnails are decoded once and kept**, for the wall and for every other
square — the roll, the favourites. Each frame gets one small JPEG in
`Caches/Thumbnails` the first time it is drawn, and decoding that is a fraction
of decoding the frame; the decoded images are held in memory at four sizes
rather than at whatever size was asked for, so the strip and the wall share
them. iOS may empty the caches folder whenever it likes, and the next square to
need one makes it again. Deleting a frame deletes its thumbnail with it.

The tap and the hold are said as an exclusive pair rather than as a button with
a hold hung off it. Any other way round, the tap fires as the finger lifts, and
the roll would drop out from under the wall that had just opened over it.

## Favorites

**Double-tap a frame to keep it** — a thumbnail in the roll, the frame in the
viewer, a negative under the sliders, or a row in the favourites. A small heart
appears in the thumbnail's lower left corner, in the same white as the corner
marks above it, because the two are one language rather than two. A frame open
in the viewer says the same thing in the row below it rather than on top of it,
opposite the label that says which of its two renderings you are looking at.

The heart on the action bar opens the kept frames as a list, one to a row: the
square on the left, and on the right when it was taken, where, and whatever was
written about it. A wall of squares is a good way to find a photograph you can
already picture and a poor way to read a roll. The heart is out while nothing is
kept: an empty list isn't worth a screen.

Tapping a row opens that frame in the viewer. Double-tapping its square lets it
go, and it leaves the list as it does. **Double-tapping the caption opens it for
editing in place**, with Save and Cancel under the field — the same division
between a tap and a double tap the roll makes, and the same caption the review
screen writes, so it lands in the sidecar and in the file's EXIF exactly as it
does there. A row with nothing written on it says *Add a caption*, which is
where one gets written.

A swipe in the viewer walks the roll, however the frame was reached. It used to
walk whichever list the frame was opened from — come in from the favourites and
you stayed among the ones you kept — which meant one gesture meant two things,
and from a short list of kept frames it meant nothing at all: two favourites,
and a swipe had nowhere to go. The strip under the frame is the roll, it scrolls
to whatever is up, and what a swipe moves along is the thing you can see it
moving along.

The list is a second window onto the same roll rather than a second roll —
nothing lives in it that isn't in the store, and keeping is one flag in the
shot's sidecar. Opening a frame from it while the develop panel is up loads it
under the sliders, the way tapping it in the roll does.

### Backing up what you kept

**Set Backup Folder**, in the menu at the top left of the list, asks for one
directory and then keeps every kept frame's files in it. The JPEG always; the
negative and its Camera Raw sidecar as well when the capture was RAW, since
apart the two of them mean nothing.

Snap does not sync anything. It writes into a folder somebody chose in the
system picker — iCloud Drive, Dropbox, Google Drive, anything with a file
provider behind it — and whatever owns that folder does the carrying. That is
the whole arrangement, and it is the reason there is no account to sign in to,
no progress bar worth watching, and nothing to configure but the one directory.
Choosing a folder your phone already backs up is the entire feature.

The rest of the menu appears once one is set: **Back Up Now**, **Change
Folder**, and **Stop Backing Up**, under a header naming where things are
going. Stopping leaves the folder exactly as it is. Those files are the user's,
in the user's folder, and an app that took them back out because a setting
changed would not be a backup — the same reason letting a frame go doesn't
reach in and remove its copy either.

Files are renamed on the way across: `Snap-2026-03-14-172309-9F3C1A0B.jpg`. The
store names its own files by UUID, which is the right name for a file nobody
opens and the wrong one for a folder somebody does — this reads as a date and
sorts as one, with the head of the UUID after it so two frames taken in the
same second stay two files. The `.dng` and `.xmp` take the same base name,
since Adobe finds a sidecar by matching it. And because the name is a function
of the shot rather than of when it was sent, a frame kept, let go and kept
again recognises its own copy instead of writing a second one.

**Under each caption, the row says what the folder has of it** — *Backed up ·
JPEG + RAW*, small and grey, next to nothing to read and nothing to do. It sits
below the caption because the lines above it are what the photograph is and
this is what has happened to it since, and because it is the only line in the
row with anything to do. While files are actually going across, the pane's
title reads **Backing Up** — said once, at the top, rather than as a spinner on
every row.

### The one case that isn't quiet

A folder somebody can open is a folder somebody can delete out of, so the
folder is *checked* rather than assumed. When a file that was copied is no
longer there, the row turns yellow, says which of the two formats went, and
offers the only two answers there are: **Resend**, or **Remove from Favorites**.

It does not simply put the file back. Re-copying on sight would be an app
arguing with a person about their own folder, and would make a deletion
impossible to carry out — the second answer exists because deleting the file
was very often the point. Yellow is already the colour of a reading that wants
looking at here; the EV number past a stop and a half wears the same one.

The same warning covers a copy that didn't finish, and a folder that has stopped
resolving — signed out of, renamed away, a provider uninstalled — which is worth
saying rather than reporting every frame as safely backed up somewhere
unreachable.

A file that is in the folder but not on *this* phone is a placeholder rather
than an absence: iCloud lists it as `.name.jpg.icloud`, which is the backup
working, not the backup failing, and the check reads the name back through
before deciding anything.

### Why none of it is in the way

The rule this is built around is that it may cost nothing at launch and nothing
at capture. So nothing runs on the way up, nothing is called from the shutter,
and every pass happens on one serial queue at utility priority, with the
folder's security scope held for exactly as long as the work takes.

Three moments start a pass, and there is no fourth:

| | |
| --- | --- |
| **A frame was kept** | Copies whatever the folder hasn't got, which is almost always the one file. Keeping is a decision made after the photograph rather than during it, so this is a moment with nothing else happening in it. |
| **The favourites opened** | The one screen any of this is visible on, and so the one worth a look at the folder. |
| **The app came forward** | Deferred four seconds, and dropped entirely if the folder was listed within the hour and nothing is outstanding. |

The third is the only one that can land near a launch, and it is the one that
does least: it waits for the camera to have its moment, and most of the time it
wakes up, reads a date, and goes back to sleep. Checking is one directory
listing — asking after each file on its own would be a round trip to the
provider per frame per format — and what came back last time is remembered in
`Documents/Backup.json`, which is a cache rather than a record. The folder is
the truth. If that file doesn't decode, the next listing rebuilds it; the one
thing it is there for is telling *never copied* apart from *copied, then taken
out*, which are the two cases that want opposite answers.

What the picker hands over is a URL that stops working when the app is
relaunched, so what is kept is a bookmark to the folder rather than a path —
the one thing that survives it being renamed or moved. Resolving one can go out
to a file provider, so it happens on that same background queue and never for
the sake of drawing a menu: the folder's name is remembered separately, which
is all the menu needs to say where things are going.

## Background snapshots

*Experimental.*

Put a camera app down without closing it and come back an hour later, and the
preview is still showing the frame it froze on when you left — a photograph of
wherever you were standing when the phone went in your pocket. Every camera app
does this. None of them keeps it: the frame is thrown away the moment the
session restarts.

Snap keeps it. The starburst at the right of the action bar opens them as a
grid — a wall of squares, which is the right way to look at frames nobody
composed and nobody wrote anything about. Tap one to see it whole, with when and
where it was left behind under it; long-press for **Share JPEG** or **Delete**.

The menu at the top left holds the three things you can do to the collection
rather than to one frame: **Select** turns the wall into checkboxes, with export
and delete for whatever you tick; **Export All** hands the lot to the share
sheet; **Clear** empties it, after asking.

They live in `Documents/Snapshots`, one JPEG each, named for the moment they were
left — `2026-11-10_14-03-22_<UUID>.jpg`, local time, so that a batch shared out
of the app arrives sorted — apart from the roll and never
written to the camera roll: these are not photographs anybody took, and they
shouldn't turn up in a year's worth of ones that were. They carry their look in
EXIF like everything else the app writes, since they were graded on the way to
the screen — and the moment and the coordinate go in with it. AVFoundation
stamps a real capture with the time it was taken but hands over nothing at all
for a frame taken off the preview, so Snap writes both itself. A snapshot is a
photograph of somewhere at some time like any other, and that belongs in the
file rather than in a list the app keeps beside it.

Two hundred are kept and then the oldest go — one lands every time the app is
put down with the preview up, which over a month is a great many frames of the
inside of a pocket, and an experiment shouldn't quietly fill a phone.

### Why it is done in two halves

The frame is *rendered* when the app goes inactive and *written* when it goes to
the background, which are two different moments on purpose.

What the renderer is holding is a recipe rather than a picture — the graded
frame is a chain of Core Image filters that costs nothing until something draws
it. Drawing it is Metal, and an app that reaches for the GPU once it is in the
background has its command buffer killed. Inactive is still the foreground: it
is the same moment an app blurs itself before the switcher takes its picture,
and rendering there is allowed. So the JPEG is encoded on the way out and held
in memory, and going to the background is only a file write.

Which also gives the feature its cancel. Inactive happens for anything that
takes focus — a notification, the control centre, a glance at the switcher — and
most of those come straight back. Returning to active throws the held frame
away, so only actually leaving keeps one.

### Which framework says so

Those two moments are `UIApplication`'s `willResignActive` and
`didEnterBackground`, and which API they are asked for from is the whole of why
this used to work most of the time rather than all of it.

It read SwiftUI's `scenePhase` first, whose `.inactive` and `.background` are
meant to be exactly the same two moments. They are, for every way of leaving an
app except the commonest way there is of putting a camera down: **lock the
screen and the scene stays inactive rather than going to the background.** So
the frame was rendered on the way out, held in memory, and then thrown away by
the cancel on the way back in — the write it was waiting for never came. The
home screen, the app switcher and opening something else all reported
themselves properly, which is precisely what made a bug that fired every single
time look like flakiness.

UIKit posts both notifications for a lock as it does for anything else. Nothing
else about the arrangement changed: the same two halves, at the same two
moments, asked for from the framework that has always been explicit about them.

A frame is kept only when the live preview is what is on screen. A saved frame
in the viewer freezes as itself, and that one is already in the roll; a negative
under the sliders freezes as a re-development of a frame that is also already in
the roll. Neither is a moment about to be lost.

## Sub-profiles

The look is built in daylight, and daylight is not where every photograph gets
taken. Under a warm lamp it comes out yellow, because a profile that assumes
5500K has no way to know it isn't; in a dark room it comes out grainy, because a
curve built to open shadows opens the sensor noise living in them.

Both are corrections rather than changes of mind about the look, so they don't
touch it. **Three small buttons at the left of the row above the shutter** — a
house, a moon and a leaf — lay a named handful of settings over the top of the
base profile, lit in the one colour this interface has for something switched
on:

| | Sets |
| --- | --- |
| **Indoor** | Temperature −20, which takes the yellow off a lamp-lit room without pretending it is daylight |
| **Night** | Exposure −0.6 and Shadows −40 — down, and shadows *closed* rather than opened, since what is in the shadows of a dark frame is mostly noise |
| **Infrared** | Infrared 100 — colour infrared film, described under [Infrared](#infrared) |

The third is not a correction for a room but a different film, and it is here
rather than among the sliders because it is the same kind of switch: a few
settings laid over whatever the base is, gone again with the same tap.

A sub-profile *sets* the settings it names rather than nudging them, so a toggle
means the same thing wherever the base happens to be sitting, and switching it
off puts the frame back exactly. Both at once apply in the order they sit in the
row.

### What it does not get to do is win an argument with the slider

Setting rather than nudging had one consequence nobody wanted: with Night lit,
three of the develop panel's controls did nothing. Exposure moved, and Night put
it back to −0.6 on the way to the renderer; Shadows moved, and Night put it back
to −40; Temperature under Indoor, the same. The number on the row changed and
the photograph did not, which is the one thing a develop panel may never do.

So the hand wins. **Taking hold of one of those sliders takes that setting back
off the sub-profile**, and the sub-profile leaves it alone from then on — the
rest of what it sets carries on as before. Every slider in the panel changes the
photograph, whatever is lit above the shutter. It is the same for the other way
Exposure is reached, the tap on the EV readout, since it is the same setting and
a control that reported a value rather than making one would be no better
there. (The wheel beside the frame is the camera's compensation rather than
this setting, so Night has nothing of its to hold.)

**Switching a sub-profile off and on again hands it back.** A toggle has to mean
the same thing every time it is pressed, and a correction that remembered which
of its settings had been argued with last time would not — so a fresh light is a
fresh correction rather than one with holes in it.

Which settings have been taken back travels with the frame, in its EXIF beside
the base profile and the flags, for the same reason the flags do: so a shot can
be reopened and re-developed as the photograph it actually was.

Nothing here edits the base profile. The develop panel's sliders go on showing
the base values while one is lit, because the base is still what is being worked
on — the sub-profile is laid over it at the moment of rendering, by
`PositiveFilmProfile.resolved`, which is what every bake, capture and sidecar
goes through. What is *stored* keeps the two apart: the frame's EXIF carries the
base profile and the flags separately, so a shot can be reopened with its
sub-profile still switchable rather than baked into numbers nobody can pick
apart again. **Use Develop Settings** on such a frame lights the same buttons it
was taken with.

A frame taken with one lit says so on the review screen: the same house, moon
or leaf sits beside its shutter speed, in the same yellow.

### Temperature

Indoor needs a white balance to work with, so the Basic panel has one — a
**Temperature** slider in Lightroom's relative −100...100 units, negative for
cooler, first in the section the way a white balance comes first in any raw
pipeline.

It is baked into the same lookup table as everything else that is a pure
function of colour, which is what keeps the preview and the capture identical.
The maths is the temperature axis of a white balance and nothing more: red one
way, blue the other, green untouched, ±25% at full deflection, with the gains
divided through by what they do to white so the frame changes colour without
changing brightness. Green is the tint axis, and Snap has no tint slider — one
axis is what fixes a room.

The negative is the one place it can't fully follow. Camera Raw keeps a raw
file's white balance in Kelvin and reserves `crs:IncrementalTemperature` for
relative edits, which it may well ignore on a DNG; the sidecar writes it anyway
when it is non-zero, and where it is ignored the negative opens at the
temperature it was shot at, which is the honest fallback.

### Infrared

Colour infrared film records three layers each shifted one band down the
spectrum: its red layer sees infrared, its green sees red, its blue sees green,
and blue light is filtered off altogether. Foliage reflects infrared strongly —
chlorophyll is transparent to it — so trees come out red and pink; a sky has
almost none and goes deep blue; skin turns pale and waxy; a red flower comes out
yellow.

A phone sensor sits behind a filter that stops infrared, so there is no
infrared record to use. The other two layers are real — the graded red moves to
green and the graded green to blue — and the red is given an *estimate*: the
scene's brightness, leaning on green, raised by how much greener than blue a
colour is and lowered by how much bluer. That is roughly what reflects infrared
and what doesn't, and its weights sum to one over a neutral, so grey stays grey
and white stays white. It is a simulation and reads as one up close — a green
car comes out as red as a tree does — but it gets the four things the film is
recognised by.

It is a stage in the lookup table like every other function of colour, so the
preview and the capture are identical. The estimate is taken from the scene
before the look's own colour mixer, which crushes greens, and the mapping is
laid on *after* it, since the look takes purple and magenta almost out and
those are the colours infrared foliage comes out as. With black and white on as
well, the frame is the infrared record on its own: white trees under a black
sky, which is black-and-white infrared film.

The amount is a slider, **Infrared** under Calibration, 0 to 100, and the
sub-profile sets it to 100. Like Temperature under Indoor, taking hold of it
takes it back off the sub-profile. Camera Raw has no channel mixer, so the
negative's sidecar can't carry it: a negative shot under the leaf opens in
Lightroom in colour, which is the honest fallback.

## Exposure

Two of the three classic modes mean something on a phone. An iPhone lens has a
fixed iris — `AVCaptureDevice.lensAperture` is read-only because there is
nothing to move — so aperture priority would be indistinguishable from auto,
and nothing sits where that button would be. The f-number was shown there for a
while as a readout; a number that never changes doesn't earn a place among
controls that do.

### Two pins, and the four things they mean

The column beside the frame is four cells: **A**, the shutter, the ISO, **M**.
The two in the middle are the settings themselves rather than letters standing
for them — they read what the camera is actually running at, **1/250** and
**ISO 400** — and tapping one opens the row that changes it.

**Colour says who is holding it.** Yellow means that setting is pinned, grey
means the camera is choosing it, everywhere the setting appears: the cell in the
column, the label at the head of its row, and the chosen stop within the row.
There is no fifth thing yellow can mean in this interface.

Each of the two is pinned or not on its own, and the *mode* is the reading of
that pair rather than a switch of its own:

| Shutter | ISO | Is |
| --- | --- | --- |
| camera | camera | **Auto** |
| pinned | camera | Shutter priority |
| camera | pinned | ISO priority |
| pinned | pinned | **Manual** |

**A** lets both go. **M** takes both, borrowing whatever the camera had arrived
at rather than jumping to numbers nobody chose, and opens both rows. The other
two states are reached by pinning one setting and leaving the other alone.

This is a repair as much as a rearrangement. The mode used to be the thing that
was stored, and the pins hung off it — so choosing an ISO while the mode said
auto set a number that auto then ignored on its way past, handing the whole
exposure back to the camera. The ISO you picked did nothing. A pin is a pin now,
and the mode is only its name.

### Neither priority is a mode iOS has

`setExposureModeCustom(duration:iso:)` fixes both halves; there is nothing in
between it and full auto. So both priorities are built the same way — pin both,
then nudge whichever half the photographer isn't holding toward the meter, using
`exposureTargetOffset`, which reports its error in stops.

Stops are exactly the units ISO scales in, so shutter priority is a single
multiply. Duration scales linearly with exposure, so ISO priority is the same
multiply on the other number. `AVCaptureDevice.currentExposureDuration` and
`currentISO` are the sentinels for "leave that half where it is", which is what
makes a half-pinned state expressible at all.

ISO priority bottoms out where the format does: a dark room at ISO 100 runs out
of shutter before it runs out of dark, and the frame is simply under. The EV
readout says so, which is the honest answer — quietly moving the ISO somebody
pinned is not.

### The rows

Tapping the shutter cell or the ISO cell opens that setting's row under the
frame, and tapping it again closes it; **M** opens both, **A** closes both. The
offered stops are trimmed to what the active lens and format actually accept,
and **AUTO** heads each row — handing that setting back is a choice like any
other, and it used to be buried in a menu.

The screen holds both rows' worth of height whether or not either is open, so
opening one reveals a row rather than pushing the frame, the shutter and the
roll down to make space.

### The meter, and what the preview can't tell you

Exposure itself needs no simulating. There is one session and one device input,
and `setExposureModeCustom` is set on the *device*, so the preview stream and
the still are exposed identically — choosing a fast shutter at low ISO in dim
light darkens the preview by exactly the amount it darkens the photograph.

Two things still differ, and neither can be previewed away. The preview is a
binned frame that has been through Apple's video noise reduction, while the
still is full-resolution RAW with every noise-reduction knob at zero — so a
high-ISO frame will be grainier than the preview promises. And the still is
one exposure where the preview is a stream, so a slow shutter's blur only
partly shows.

Rather than guess at those, Snap does what a camera does and meters. The EV
readout under the frame is `exposureTargetOffset`: how far the chosen settings
sit from what the meter wants, in stops, negative for under. It is up whenever
the camera is what the screen is showing, auto included — it used to appear only
for the modes that drive the exposure by hand, on the grounds that auto holds it
at zero, but it does not sit at zero: it wanders while auto chases the scene,
and watching it settle is how you know the meter has. Past half a stop it
brightens; past a stop and a half it turns yellow. Anything that isn't the
camera puts it away — a saved frame in the viewer, a negative under the sliders
— since the reading belongs to whatever is about to be taken, and both of those
are photographs that already exist.

Tapping it takes the reading back the other way: a frame the meter calls 1.5
stops under sets Exposure to +1.5. It replaces rather than accumulates, because
the reading is about what the camera is doing and doesn't move when the develop
exposure does — so tapping twice means the same as tapping once. This is a
correction in the develop rather than in the camera; to fix it at the sensor
instead, move the shutter or ISO row and watch the number come back to zero.

The readings themselves are kept off `CameraModel` on purpose. They change
several times a second, and anything published there invalidates the whole
camera screen at that rate — enough to make a long-press menu flicker and
swallow the tap that follows it. `ExposureMeter` is its own small observable,
watched only by the two things that want it: the EV readout, and the exposure
column, which redraws four small cells rather than a screen.

It carries three numbers — the offset, and what the camera has actually settled
on for ISO and for shutter — and all three are read off the device rather than
remembered from the last thing the app set, which is what makes the two cells
right in auto as well as by hand. Each drops changes finer than it can show: a
tenth of a stop for the offset, a whole number for ISO, and for the shutter a
sixteenth of a stop, since the difference between 1/60 and 1/61 is not worth a
redraw and the difference between 1" and 1/2" is the same size.

Video HDR is switched off for the same reason. Left on, the video stream gets
local tone mapping the still explicitly does not, so the preview would show
recovered highlights and lifted shadows the negative never had.

Holding to focus moves focus only. Choosing what is sharp and choosing what is
bright are separate decisions, and the exposure controls own the second.

A rule-of-thirds guide sits over the live preview. Holding anywhere on it for
a second pins focus to that point and marks it with a yellow ring; any tap lets
it go again. What is pinned is the point on the screen rather than the distance
it was at: the camera goes on autofocusing on whatever is under the ring as the
frame moves, rather than focusing once and holding that distance.

**The point holds until it is let go**, whatever else changes: switching lens,
going macro, turning on a long or double exposure, opening a frame and putting
it down, the app going away and coming back. It used to be let go on a lens
change, as if it were a fact about the glass; it is a decision about the frame,
so the camera keeps it and puts it back on each new lens. While it holds,
face-driven autofocus is off. iOS has it on by default, and it takes focus to
any face that comes into the frame whatever point was asked for — which is what
made the pin hold for a while and then wander once the scene changed. It goes
back to iOS's own setting when the point is let go.

A monochrome frame stays monochrome. Loading one for re-developing switches
B&W on and locks it: the colour it was rendered without isn't in the JPEG, and
re-developing it back to colour would quietly produce a different photograph
from the one that was taken. Exporting the DNG still gets you the colour. It
stays on afterwards, like everything else the last negative put on the sliders
— see [Re-developing a negative](#re-developing-a-negative).

Frames from the **JPG** button, and from **PS** before it, have no negative, so they can't be re-developed — they show
dimmed in the roll while the panel is open, don't respond to a tap, and put
**Develop** out
while one is in the viewer. Their menu still works; they can be shared,
deleted, or have their settings borrowed.

**JPG** beside the shutter, a picture glyph in a ring, takes a full-resolution
frame without the RAW loop. The shutter asks the sensor for Bayer RAW and
develops it itself; this asks Apple's pipeline for a finished JPEG instead — at
speed rather than quality, so it does as little multi-frame work as it can —
and grades that with the look. It goes through the same buffer as the
shutter's frames, so the button is free again as soon as the frame is off the
sensor and the frame takes its place in the roll at once; it just has far less
to develop when its turn comes. There is no negative behind it, so it can't be
re-developed, and the look lands on Apple's rendering rather than on sensor
data, which is a different photograph from the shutter's. Long and double
exposure are the shutter's, so this is always one plain frame.

It replaced **PS**, which saved the preview frame itself: quicker still, but
at preview resolution.

**The circle with a diagonal through it**, to the left of the shutter as JPG is
to its right, renders the frame monochrome; switching it on inverts it to a
white disc with a black cut. **It is the one setting that outlives the app**:
everything else on the sliders goes back to the built-in look on a cold launch,
but black and white is a way of seeing rather than a correction for a frame,
and somebody who shoots that way shouldn't have to say so again every morning.
It is kept in `UserDefaults` wherever it changes — this disc, the panel's
toggle, a monochrome negative loaded under the sliders, or **Reset**, which
puts it back to colour along with everything else. Since it counts as a
departure from the built-in look, **Reset** is red from launch when it is on. The conversion happens at the *end* of the grade
rather than the start — so the colour mixer still shapes it, the way a
black-and-white mixer does:
desaturating a band changes that band's luminance. The negative keeps its
colour data, since this is how the frame is rendered rather than what was
recorded, but peeking at it behind a monochrome look shows it desaturated so
the two are comparable.

Storing full-resolution copies is what makes Share work on the original file
rather than a thumbnail; it also means the app's storage grows with use, and
Delete is the way to reclaim it.

## Re-developing a negative

The roll rides up with the bar when the panel opens, so it sits between the two.
Tapping a frame in it loads that frame's negative under the sliders in place of
the live camera, and moving a slider regrades it as you go — the label under the
frame reads **JPEG**, and holding the frame peeks at the ungraded development
the same way the saved-frame viewer does, where it reads **RAW**. It used to
read VERSION, which named the screen rather than the frame; the screen already
says Develop at the other end of the bar, and the one question that corner
answers — which of the frame's two renderings am I looking at — is the same
question it answers in the viewer, so it gets the same two answers. The loaded
frame is outlined in its thumbnail, and the strip scrolls to it — when the panel
opens, since a frame chosen on the way in may sit well down the roll, and again
each time a swipe steps to the next negative. Tapping that same thumbnail again
puts the negative down: the live preview comes back under the sliders, still
open.

**The frame arrives wearing the settings it was taken with.** Its own look goes
onto the sliders as it loads — however it was reached: tapped in the strip,
swiped to, opened out of the favourites or the wall, or carried in from the
viewer when Develop was pressed. It used to load under whatever happened to be
on the sliders, which showed a photograph nobody had ever taken — the last
frame's grade over this frame's negative — and made the roll under the panel a
line of thumbnails that lied about what tapping one would produce. Now the
sliders say what the frame is, and the panel opens on the photograph rather than
on a version of it.

**Unless the sliders have been moved.** Going from one negative to the next
with anything changed from how the first was captured takes those settings
along, so a look worked out on one frame can be walked across the roll. A
monochrome frame still comes out in black and white, and the frame after it
gets back whatever black and white was before. **Reset** puts the frame under
the sliders back as it was captured, and from there each frame arrives as itself
again. Holding **Before** always shows the frame as it was captured.

**And they stay when the panel closes.** Whatever was last developed is where
the develop screen was left, and the camera picks up from there — one look, one
set of sliders, wherever you are standing on it. Nothing is quietly put back on
the way out. The one thing that ever was, black and white after a monochrome
negative, is not any more: a look that restored one setting out of forty would
be harder to predict than one that restores none.

So once the panel is closed, a **small red camera** appears between Develop and
the heart whenever the camera is wearing something other than the app's own
look — which a frame captured in unusual settings can leave behind as easily as
an afternoon at the sliders. Tapping it puts the built-in look back. Black and
white and the sub-profiles stay as they are, since each has its own switch beside
the shutter; the camera's test is Develop's, so the two go red together, and
both go back to normal with the one tap.

**Snap** becomes **Capture Version** while a negative is loaded, and runs the same
pipeline the shutter does — develop, crop, grade, encode, square the DNG,
embed the settings — over the stored sensor data instead of the sensor. The
result is a new shot in its own right, not an edit of the old one, which is
why both share `prepareNegative`: a captured file and a re-developed one should
be indistinguishable apart from where the photons came from.

Re-grading is cheap because the negative is demosaiced once at viewer size and
kept; only the **Apple Tone Curve** slider feeds the RAW pipeline itself, so
only that one costs a re-develop.

## The develop editor

**Develop**, at the left of the action bar, fills everything below the bar with
every knob the look exposes and lights while it does. It is laid out the way
Lightroom's develop module is on a phone: a histogram across the top, one tool
open at a time, and the row of tools along the bottom, where the thumb already
is — **Light, Curve, Color, Grading, Effects, Detail, Geometry, Calibrate,
RAW**. A dot over a tool means something in it has moved off the look; the last
tool used is the one that opens next time. Moving a slider regrades the live
preview.

It used to be one long list of collapsible groups. Forty-odd sliders in a list
is a wall however it folds, and the group being worked on shared the screen with
every group that wasn't.

### The tools

- **Light:** Exposure, Contrast, Highlights, Shadows, Whites, Blacks.
- **Curve:** the region curve (Highlights, Lights, Darks, Shadows) or a point
  curve for RGB, Red, Green or Blue, drawn over the frame's own histogram. Touch
  the curve to add a point and drag it; drag a point out of the box to take it
  off; double-tap to straighten. Under it, the look's own S-curve and black lift,
  which every frame wears beneath whatever is drawn above.
- **Color:** Color or Black & White, white balance (Temperature and Tint),
  Vibrance and Saturation, and the colour mixer — one band at a time, picked from
  a row of its colours, with Hue, Saturation and Luminance.
- **Grading:** shadow, midtone, highlight and global wheels, each with its own
  Luminance, and Blending and Balance for where the three ranges meet.
- **Effects:** Texture, Clarity and Dehaze; a post-crop vignette (Amount,
  Midpoint, Feather); and grain (Amount, Size, Roughness).
- **Detail:** sharpening (Amount, Radius) and noise reduction (Luminance,
  Color).
- **Geometry:** Straighten and the two perspective corrections. The square is
  kept full: turning or tilting the frame scales it up just far enough that no
  corner shows an edge.
- **Calibrate:** the three primaries and the Infrared amount.
- **RAW:** what landed in the last negative, the Apple Tone Curve, Load and Save,
  and Copy Adjustments.

### How the controls behave

A slider moves by how far the finger travels, not to where it lands, so a value
can be nudged without the thumb covering it; drag below the slider as you go and
it moves finer, down to a quarter speed. A vertical drag scrolls the panel
instead. Double-tap any slider to return it to neutral. Where the look's own
value isn't neutral, a small mark on the track shows where it sits, and every
section heading has a reset that puts just that section back the way Reset
would: as the frame was captured, or on the built-in look over the live camera.
The dots on the tools count from the same place.

Hold **Before**, beside the histogram, to see the frame as it was when it came
under the sliders; let go to come back. It only changes the screen: a capture
made while it is held still wears what the sliders say.

The histogram is read off whatever the viewer is drawing, a few times a second,
and lights a corner triangle when the shadows or highlights clip.

A saved frame that was open in the viewer comes along, as the negative behind
it rather than as the finished JPEG it was: same square, same subject, but live
under the sliders and ready to be re-developed. Develop changes the controls, not
what is being looked at.

Which is why **Develop** goes out while a JPG-button frame is up. It keeps no
negative, so there is nothing behind that JPEG for the sliders to reach — the button is dim rather than misleading, and
putting the frame down with the **X** brings it back.

The panel's own three actions are in three different places, because they are
three different kinds of thing.

**The capture is a button of its own under the frame**, centred, where the
shutter would be if you followed the frame's middle down. It says what it will
make rather than what it is: **CAPTURE VERSION** over a negative under the
sliders, **CAPTURE** over the live camera.

It was briefly the label in the corner — the one that used to read VERSION —
which put an action in the one place on that row reserved for saying what
something *is*. The corner is a label again, and the button is a button.

**Load Settings** and **Save Settings** sit side by side in the RAW tool, under
its notes. Load offers every shot as a card, newest first;
tap one to put its settings back on the sliders, swipe to delete. Save captures,
then asks for a title (defaulting to the timestamp) and a caption, and keeps the
look with the frame. They are neither ways out of the panel nor sliders, and the
last tool is the one place that is neither.

Capture and Save both capture, store, and save to the camera roll — the only
difference is that Save ends at the naming sheet. Both mark the frame as made in
the develop screen, so the roll shows where it came from. Neither goes through
the shutter's buffer: both are made while you wait, and both wait for it to be
empty before they start.

All three of these were a menu on the action bar before that, and a bar across
the bottom of the panel before that. A menu is a good place for things that have
nothing to do with each other; these three each have somewhere they belong.

### What the frame is

At the top of the sliders, while a negative is loaded, four short lines say what
is being developed: **when and where** on the left, **shutter and ISO** on the
right. A photograph is placed by time and by ground, and taken at a shutter and
a sensitivity, so each side reads as a pair — the first line of each carries the
reading and the second qualifies it. The same four lines sit under a frame open
in the viewer, in the same place relative to it, since the question there is the
same one.

**A trash glyph sits just left of the shutter and ISO**, and throws that frame
away — the store's JPEG, its negative, its sidecar, and the camera roll's copy,
exactly as **Delete Image** does anywhere else. The develop screen had no way to
do it: Share and Delete flank the **X** on the review screen, and that whole row
is one of the things that leaves upward when the panel opens, so a frame you had
just decided against had to be put down and picked up again somewhere else. It
goes here rather than on the bar because it is about *this* frame, and this is
the row that is about this frame. It is absent over the live camera, along with
the rest of the readout: nothing has been taken yet.

**Tapping the place opens it in Google Maps** — an ordinary
`https://www.google.com/maps` link, which the app claims, so the tap lands in it
when it is installed and in a browser showing the same map when it isn't. Going
through a URL scheme instead would mean declaring it in the Info.plist for the
sake of asking whether the app is there.

Everything comes out of the file rather than out of the app's own records, the
same way the look does, so a frame taken by an older build still describes as
much of itself as it recorded. The timestamp is EXIF's `DateTimeOriginal`,
falling back to the shot's own; the shutter reads as a fraction until it passes
a second and as seconds after that; the coordinate is turned into the name of
somewhere by CoreLocation, and reads as degrees until that comes back — and goes
on reading as degrees if it never does. Reverse geocoding is a network round
trip that Apple rate-limits, so every answer is kept: a roll shot in one
afternoon is mostly one place.

The section is absent while the sliders are over the live camera. That isn't a
photograph yet — it has no timestamp and no place, and its shutter and ISO are
already on the rows above the panel.

**iOS never writes a coordinate into a capture.** `AVCapturePhoto.metadata`
carries exposure, lens and timestamp and nothing about where the phone is, so
Snap asks CoreLocation itself and writes the GPS block on the way to JPEG —
which means the coordinate travels with the file to the camera roll and through
the share sheet, not just to this readout. The fix is asked for while in use
only, to a hundred metres, and one older than five minutes is dropped rather
than written: a photograph is placed to the street, and no coordinate beats the
wrong one. A re-developed negative inherits the place of the frame it came from,
since it is the same photograph.

### Trading preview for panel

A handle fades into the centre of the action bar while the panel is open.
Dragging it up pulls the bar, the roll and the sliders over the preview, and the
square gives up exactly what they gain, which keeps the frame square while it
shrinks. The drag stops at 45% of the width — past that the viewfinder has
stopped being one. Closing the panel hands the whole square back.

### Copy Adjustments

At the foot of the sliders, **Copy Adjustments** puts everything that has moved
off the built-in look on the clipboard, one setting per line, each named the way
its slider is. Settings still sitting at their default are left out, so what
lands in a note is the *difference* — which is what a look is, and what would be
pasted back into `PositiveFilmProfile.swift` to make it the new default. The
button reads Nothing Adjusted while there is no difference to copy.

Those lines are printed under the button as well. The clipboard is not a place
you can look, and this is also the shortest way to read what a frame actually
is without walking forty sliders looking for the ones that moved. A lit
sub-profile is named there rather than expanded into the settings it sets,
since it is a switch rather than an edit.

### Keeping sliders responsive

Re-baking a 64³ LUT on every frame of a drag is too slow, so a drag bakes at
32³ and releasing the slider commits a 64³ bake; captures always force the full
resolution regardless. The split is measured, not guessed. Against the exact
per-pixel grade, 64³ holds worst-case error to ~1.8/255 (mean 0.1/255) with a
neutral ramp inside 0.3/255; 32³ roughly triples that. The error is a smooth
shift rather than a step, so it shows up as a faint tint on one hue, never as
banding.

Bakes are coalesced: during a drag many requests pile up behind one bake, and
only the newest survives.

### The look

An approximation of the Ricoh GR II *Positive Film* image control: punchy
midtone contrast, recovered highlights, a crushed black point under lifted
shadows, crushed yellows and greens shifted toward aqua, reds and blues held or
pushed, and magentas taken almost out.

Everything that is a pure function of colour — camera calibration, contrast,
vibrance, the eight-band HSL mixer, the tone curve — is baked once into a 64³
lookup table at launch. That collapses the whole grade into one texture fetch
per pixel, so it costs the same whether the chain is simple or elaborate, and
it guarantees the preview and the saved file are doing identical maths.

The stages that are *not* per-pixel stay as real filters around the LUT:
highlight/shadow recovery, and clarity as a wide low-amplitude unsharp mask.
The unsharp radius is a fraction of the image's short edge rather than a fixed
pixel count, which is what keeps the 1080px preview and the full-resolution
capture looking like the same photograph.


One deliberate deviation from the source profile: it lists Green as Hue −35 but
annotates it *"shift toward aqua/blue"*, and in Lightroom a negative green hue
moves toward yellow. The teal-shifted foliage is the defining half of this
look, so the stated intent wins. See the comment in `PositiveFilmProfile.swift`.

## No shutter sound

Snap takes photographs silently, everywhere iOS lets it — which, since iOS 18,
is everywhere except the places whose law requires the sound. The shutter
already knocks and the frame already blinks, which is two ways of telling the
one person who needs telling; the sound tells everybody else, and a camera
that announces itself to a whole street is the opposite of what StreetPad is
for. `AVCapturePhotoOutput.isShutterSoundSuppressionSupported` says whether
this is one of those places, and where it is false the sound plays as before:
asking anyway would throw. Before iOS 18 there is no asking, and the sound
plays.

## The volume buttons

Either volume button is the shutter. Pressing one takes exactly the photograph
tapping the ring under the frame would have taken — the same haptic, the same
flash, the same file. A phone held in two hands with a thumb on its edge is
steadier than one being poked in the middle of its own screen, and it is the
grip every other camera on the phone has already taught.

Both of them, not just the top one. Which end of the rocker is uppermost
depends on which way round the phone is being held, and a shutter that answers
to only one of them is a shutter that stops working when the phone is turned
over.

`AVCaptureEventInteraction` is what asks for them, and it arrived in iOS 17.2.
Before it the only way to hear a volume button was to watch `AVAudioSession`'s
output volume for a change and quietly put it back — a trick that raced the
volume HUD, did nothing at all when the volume was already at one end of its
range, and was never meant to work. The interaction is the sanctioned version:
added to a view, handed events that carry a phase, and delivered only while the
app is in front with a capture session actually running. It swallows the volume
change and the HUD along with the press, so nothing slides up over the frame.

`HardwareShutter` is the view that carries it, and carrying it is all it is
for. It draws nothing, refuses every touch, and lies behind the whole screen —
an interaction has to live on a view that is in a window, and where in the
window is not something it cares about.

iOS 17.0 and 17.1 get nothing, and nothing breaks: the interaction is asked for
behind an availability check, and the ring under the frame was always the
shutter.

### It fires on the press, not the release

An event arrives as `began` and then as either `ended` or `cancelled`, and the
shutter goes on `began`. A shutter release fires as it is pushed down; waiting
for the finger to come off turns a press into a wait, and a camera that waits
is a camera that misses. The cost is the cancel — a press the system takes back
after it has begun has already taken a photograph here. That is the right way
round for a camera. A frame nobody wanted is a swipe away; a frame that never
happened is gone.

### When there is no shutter, they are the volume again

They are armed exactly when the shutter is on screen and means something. Not
while a saved frame is being looked at, where the ring is replaced by an X and
the two things left to do with a photograph are share it and delete it. Not
under the loupe, which is a photograph being read rather than one being taken.
Not while a caption is being typed. And not under the favourites, the wall, the
snapshots, the look list, a share sheet or an alert — a screen over the camera
is a screen you are reading, not one you are shooting from. Disarmed, the
interaction leaves the press alone and the volume goes back to being the
volume.

**StreetPad keeps them.** It is a screen over the camera, but one to shoot from:
the keypad is a disguise, and a press on the side of a phone somebody is
apparently about to call from is the least conspicuous shutter there is.

There is no SwiftUI question for *is a sheet over me*, so that second half is
the sum of the flags that raise one: a list `CameraView` has to add to when it
grows a screen. That is the price of buttons that are never deaf and never
greedy, and it is cheaper than the alternative, which is a shutter firing into
the back of a sheet.

**The develop screen keeps them.** The shutter there is **CAPTURE** at the foot
of the sliders, and it is the same button under another name: with a negative
loaded it makes a version of that negative, and without one it takes an
ordinary frame. So the volume buttons run whatever that button would have run,
rather than a second, plainer shutter that ignored the screen it was on.

## Lock screen

`SnapWidgets` is a widget extension carrying two ways onto the lock screen,
because iOS grew a second one:

- **A circular accessory widget** that sits under the clock. Long-press the
  lock screen ▸ Customise ▸ Lock Screen, tap the row under the time, and add
  Snap. Works from iOS 16.
- **A control**, from iOS 18, which can take the place of the camera or
  flashlight button in the bottom corners — the fastest route from a dark
  screen to a photograph. Long-press the lock screen ▸ Customise ▸ Lock
  Screen, tap the button you want to replace, and pick Snap. It also appears
  in Control Centre and can be bound to the Action Button.

### Both of them open the camera, not the app

Coming in from the lock screen means a photograph is about to be taken, now.
What the app was left in the middle of last time has nothing to do with it: a
negative under the sliders, the favourites open, an exposure pinned five stops
out, a look three sliders from the one it ships with. So arriving this way puts
all of it back — capture screen, auto exposure, the wide lens, the built-in
profile, both exposures at zero, StreetPad put away — and a camera reached in a
hurry is the camera you learned rather than the one you left. The one thing
that stays is black and white, which survives a relaunch anyway and is not
something anybody is in the middle of: it is how they shoot. Opening the app any other way is
untouched: coming back to it is coming back to what you were doing.

An app cannot tell a launch from a resume, so the two entries say which is
happening by carrying a URL: `snapsquarecamera://capture`, the widget as its
`widgetURL` and the control as an `OpenURLIntent`. The control used to run an
`AppIntent` with `openAppWhenRun` and no body, which launched the app and told
it nothing — an intent performed out in the extension has no way to reach into
the app and say where the tap came from, and without an app group there is
nowhere to leave a note either. A URL is the one thing that crosses on its own.
`LaunchRoute` in the app answers it; `SnapLaunch` in the extension writes it.
One string in two targets, changed together, since the extension cannot see the
app's files.

The extension ships inside the app, so there is nothing extra to install — its
bundle identifier is the app's with `.widgets` on the end, and it has to share
the same signing team.

Its `Info.plist` lives in `Config/`, not beside the sources. A
`PBXFileSystemSynchronizedRootGroup` sweeps in *every* file under its folder,
so a plist left in `SnapWidgets/` gets copied as a bundle resource as well as
processed as the target's Info.plist — two build tasks writing the same output.
Keeping it outside the synchronised folder is what stops that; the same applies
to anything else added there that isn't source.

The app has one there too, `Config/Snap-Info.plist`, holding the URL type and
nothing else. Everything else in its Info.plist is generated from build
settings, which can say a string but not an array of dictionaries; a file and
the generated keys merge into one plist, which is the arrangement the widget's
own already had.

## StreetPad

A camera that looks like somebody dialling.

Street photography goes wrong the moment the subject sees a camera, and a phone
held up with a viewfinder on it is a camera. A phone held up with the Phone
app's keypad on it is somebody about to make a call. So StreetPad covers the
whole app with a working copy of that keypad — iOS 26's, in its Unified layout
— and takes photographs from behind it.

**Three taps on the empty space just under the frame's lower right corner**
open it. Unmarked, since a button labelled *pretend to be the Phone app* would
give the game away. It answers only over the live camera: a saved frame and the
develop panel both put a label in that corner, and neither is where a
photograph is about to be taken from. While neither exposure row is open the
target reaches down into the room they hold, so it is a corner rather than a
strip; with one open it keeps to the line under the frame and leaves the row's
stops alone.

The status bar and the home indicator come back while it is up, because the
Phone app has both. It is dark, like the rest of Snap — the app is dark-only,
and the Phone app in dark mode is the Phone app.

### The number is the session

The keys work as keys: each digit lands in the number on touch-down and plays
the keypad's own tone, which the silent switch silences the way it silences
the Phone app's. Holding zero types a plus; holding delete deletes on its own,
one digit and then quickly. And what is dialled is three numbers split by pound
signs, which the line under the number spells out — **Shots#Interval#Prep**,
where the Phone app would offer Add Number:

| | |
| --- | --- |
| **Shots** | how many photographs |
| **Interval** | seconds from one to the next |
| **Prep** | seconds from the call button to the first |

So `3#10#3` is three frames ten seconds apart, the first one three seconds
after the call — taken at 3, 13 and 23 seconds. The last two can be left off
and mean zero: `5` is five frames as fast as the camera can take them, starting
now. An interval shorter than the camera can manage means the next frame waits
rather than being dropped — for the last to come off the sensor, or, with ten
already waiting to be developed, for the buffer to have room (see [The shutter
waits for the sensor, not the darkroom](#the-shutter-waits-for-the-sensor-not-the-darkroom)).
Anything else — a star, a plus, a fourth field — isn't a session, and the call
button says so with a knock.

**The green call button starts it, and pressing it again ends it.** It turns
red with the handset down while a session runs, the way the button that ends a
call is. Each frame is taken by the same capture the shutter runs, so it is the
same look, the same file and the same place in the roll. Auto-lock is held off
for the length of a session, since a locked phone has no camera.

### It talks in the earpiece

A session says what it is doing in sound, quietly, through the earpiece — the
speaker at the top of the phone, which a phone held as if for a call has
nearest the ear, and which is quiet enough that nobody else hears it. With
headphones in, it goes to them instead.

| | |
| --- | --- |
| **Tick** | a dry click for each second of the prep, starting at the press of the call button |
| **Thud** | as each frame is taken, the run's or a volume button's |
| **Clicks** | the level guide, below |

The sounds are made in code and played at a fraction of full volume on top of a
speaker that is already quiet. The tick is a struck sine left to die away. The
thud is a struck tone falling from 150 Hz to 55 over a tenth of a second with a
little noise at its front; the earpiece barely plays below a couple of hundred
hertz, so an octave above rides along to carry it. The level guide's click is a
few milliseconds of noise and nothing else. Set the volume before opening
StreetPad: while it is up the volume buttons are the shutter, so they can't
turn it up.

It was haptics before, and haptics turned out not to come through on every
phone while the camera is running. The knocks are still tried alongside — a
start, each frame, an end — for the phones that deliver them.

The earpiece can only be reached from an audio session that is able to record,
so for the length of a session the app's audio session is *play and record*.
Nothing is recorded and no input is ever opened, but iOS may ask once for the
microphone because of it, and the reason Snap gives says exactly that. Other
audio keeps playing alongside.

**The number stays.** Running the same session again is one press, and it is
kept across closing StreetPad and closing the app. With nothing dialled, the
call button brings back the last number that started a session, as the Phone
app brings back the last number called; pressing it again calls it.

### Calls and Contacts hold it level

Calls and Contacts switch the level guide onto one axis or the other — one at a
time, since switching either on switches the other off. A small blue dot on the
icon carries the axis while it is on:

| | Axis | Holds |
| --- | --- | --- |
| **Calls** | Z, straight through the screen | the horizon — turning about it tilts a skyline |
| **Contacts** | X, across the phone | pointing straight out — turning about it tips the camera up at a building or down at the pavement, and leans its verticals |

During a session the earpiece clicks like a Geiger counter: very quiet taps at
random, sparse far from upright and quickening as the phone comes round to it —
about one and a half a second at twenty degrees off and beyond, about
twenty-five a second just short of it. **Within half a degree it goes quiet.**
The rate climbs on a logarithmic scale of the error, so the last couple of
degrees, where the aiming actually happens, get most of the change. Silence is
what to aim for, and the rush just before it is how you know you are nearly
there. It says how far and not which way. Each click is also a light tap, for
phones whose haptics come through.

The reading is gravity as Core Motion fuses it from the gyroscope and the
accelerometer — the gyroscope is what keeps it steady while the phone is being
carried, where the accelerometer alone would read every step as a tilt. The
horizon is measured from the nearest quarter turn rather than from portrait
alone, because the photograph is turned upright by quarter turns when it is
taken (see [Which way up](#which-way-up)): a phone held level on its side takes
a level photograph too. A phone lying flat has no horizon to read, so with the
horizon on it measures what is actually wrong instead — which way the phone is
facing. Neither runs outside a session: the motion hardware costs power, and a
phone clicking in a pocket while nothing is being taken is a phone being
annoying.

### Search closes it

Search, in its circle at the lower right, closes StreetPad, and a session still
running ends with it. The app leaving ends one too — the camera stops when it
goes — but leaves the keypad up, with the number on it, for coming back to.

**The volume buttons take a frame at any point while it is up** — with no
session going, during the prep, or between a session's frames — and answer
with the thud. A press that lands while the last frame is still coming off the
sensor, or while the buffer is full, waits rather than being dropped, and a
session's schedule doesn't move for it: its next frame waits the same way if
the shutter is still busy when it falls due. See also
[The volume buttons](#the-volume-buttons).

### The keypad itself

The keypad's measurements are the iOS keypad's, scaled from an iPhone at 393
points across, and they live together in `PadMetrics` at the foot of
`StreetPad.swift` so they can be held up against the real thing and nudged. Its
discs, its tab bar and its search circle are Liquid Glass when Snap is built
with the iOS 26 SDK and run on iOS 26, which is what the Phone app's keypad has
worn since 26.1; built with an older SDK, or run on an older system, they are
the dark grey discs and dark material every keypad before it had.

## Deliberately not here

Front camera, flash, zoom. The capture screen is a preview, a button, and the
roll. (Focus tap and the rule-of-thirds guide were on this list until they
weren't; the thumbnail grid the four squares now open is a way of looking at
the roll rather than a thing on the capture screen.)

Masking and preset styles. The develop panel works on the whole frame, and the
one look is the only starting point.
