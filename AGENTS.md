# Armilore 运行时构建协作约定

- 此仓库仅维护运行时构建、依赖打包和发布。产品清单、版本、源码校验值和编译配方来自 armilore-appstore 的同一提交。
- 普通分支推送不触发 Actions。面向 main 的 PR 自动校验，也可手动运行 ci.yml。仅在 main 按需手动运行 release.yml，默认只构建和校验。用户明确要求发布时才开启 publish。
- build.yml 为每个版本构建并校验 AMD64 和 ARM64。两个架构全部通过后才允许更新对应的 pkg- 标签资产。SQL 保持按需构建。
- 默认本地仅做静态检查，实际编译和测试由 GitHub Actions 运行。更改工作流时同步检查商店中的提示和中英文说明。
