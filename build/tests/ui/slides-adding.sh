# A slide added in the strip is saved
open_document /src/document-templates/sample/sample.pptx || return
expect 'content-desc="Slide 1"'
before=$(unzip -l /src/document-templates/sample/sample.pptx | grep -c "ppt/slides/slide[0-9]*.xml")
# At the end of the slide strip, behind the thumbnails
tap_in_row 'content-desc="Slide 1"' "New slide"
# Wait for the layout picker to become accessible, rather than assuming a fixed delay.
for _ in $(seq 1 15); do
    [ -n "$(center 'content-desc="Title Slide"')" ] && break
    sleep 2
done
screen > "$OUT/slides-layout.xml"
shot slides-layout
tap_desc "Title Slide"
# Wait for the newly added slide thumbnail before saving.
for _ in $(seq 1 15); do
    [ -n "$(center "content-desc=\"Slide $((before + 1))\"")" ] && break
    sleep 2
done
shot slides-adding
close_and_pull
after=$(unzip -l "$OUT/$NAME" | grep -c "ppt/slides/slide[0-9]*.xml")
[ "$after" -gt "$before" ] || fail "slides: $before before, $after after adding one"
