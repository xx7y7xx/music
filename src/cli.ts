#!/usr/bin/env node
/**
 * CLI 入口占位。
 *
 * 业务逻辑尚未实现：目前只负责打印用法，并对任何未知子命令显式失败。
 */

const USAGE = `music — 补齐 U 盘 MP3 播放器曲库缺失的元数据（骨架阶段）

用法:
  music <command> [options]

计划中的子命令（尚未实现）:
  scan      只读扫描曲库，统计标签缺失情况
  match     联网匹配（AcoustID/MusicBrainz + iTunes），生成候选
  report    输出补齐建议报告（dry-run，不写盘）
  apply     按确认过的建议写入标签

当前状态：仅骨架，未实现任何子命令。`;

function main(): void {
  const args = process.argv.slice(2);
  if (args.length === 0 || args.includes('--help') || args.includes('-h')) {
    console.log(USAGE);
    return;
  }
  console.error(`尚未实现: ${args[0]}`);
  console.error('当前只有骨架。详见 README.md 与 AGENTS.md。');
  process.exitCode = 1;
}

main();
