# raspberry pi zero 2w as game controller input

the pi zero os needs to act as a GameController
which then have a bluetooth connect to example my PS3 controller for bluetooth



# create prepared linux headless os for it
i guess some general python script to transfer to the sdcard

but should just boot with the right settings, and connected to my wifi

* NucleantHID/pi-zero/wifi.txt (ignore it for git)

i guess goal is to it work as a game controller that ios supports
and then it just relay the ps3 bluetooth signal.

but important it is connected to my wifi at start, and ssh enabled, so we can configure it..


# NucleantHID
we need the startup of this HID library
that allows support of various gamepad inputs and other hid devices
that NucleantUI apps can use and forward inputs directly to some game engine or whatever

for now we just need HID for our pi acting as a gamecontroller

dont know if pi just acts as ps4 controller
then we can cover ps4+5 that way..
and pi just faking being a ps4 controller and by default works as that.. dont know