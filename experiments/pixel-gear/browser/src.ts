import "./style.css";
import { createBloodPixelGearKernel } from "../blood_kernel.ts";
import { createPixelGearKernel } from "../kernel.ts";

const host = document.querySelector("main");
if (!(host instanceof HTMLElement)) throw new Error("pixel gear experiment requires <main>");
const create = location.search === "?kernel=blood"
  ? createBloodPixelGearKernel
  : createPixelGearKernel;
const kernel = await create();
const { mountPixelGearDemo } = await import("./demo.ts");
mountPixelGearDemo(host, kernel);
