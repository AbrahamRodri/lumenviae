// A page that turns by a patch: a patch keeps the scroll of the page
// before, so the next one would open part-way down. The element carries
// which page is shown in `data-page`; when that changes the window is at
// its top, with no travel.

import { pageScroll } from "../scroll"

export default {
  mounted() {
    this.page = this.el.dataset.page
  },

  updated() {
    if (this.el.dataset.page === this.page) return
    this.page = this.el.dataset.page
    pageScroll().jump("top")
  }
}
