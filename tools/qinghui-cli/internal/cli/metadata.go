package cli

import (
	"context"
	"fmt"
	"sort"
	"strings"
	"text/tabwriter"

	"github.com/spf13/cobra"
)

func newMetadataCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "metadata",
		Short: "查看清单、分类、标签和筛选器",
	}
	command.AddCommand(
		newMetadataListCommand(app, "list", "查看全部元数据"),
		newMetadataProjectsCommand(app),
		newMetadataCategoriesCommand(app),
		newMetadataTagsCommand(app),
		newMetadataFiltersCommand(app),
	)
	return command
}

func newMetadataListCommand(app *App, use, short string) *cobra.Command {
	return &cobra.Command{
		Use:   use,
		Short: short,
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			raw, err := fetchMetadata(app, cmd.Context(), "metadata.list")
			if err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(raw)
				return nil
			}
			fmt.Fprintf(app.Out, "清单：%d\n分类：%d\n文件夹：%d\n筛选器：%d\n",
				len(items(raw["projects"])), len(items(raw["categories"])),
				len(items(raw["folders"])), len(items(raw["filters"])))
			return nil
		},
	}
}

func newMetadataProjectsCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:     "projects",
		Aliases: []string{"project"},
		Short:   "查看清单",
		Args:    cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			raw, err := fetchMetadata(app, cmd.Context(), "metadata.projects")
			if err != nil {
				return err
			}
			return printMetadataItems(app, items(raw["projects"]), []string{"ID", "名称", "归档", "颜色"}, func(item map[string]any) []string {
				return []string{text(item["id"]), text(item["name"]), boolText(item["archived"]), text(item["color"])}
			})
		},
	}
}

func newMetadataCategoriesCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:     "categories",
		Aliases: []string{"category"},
		Short:   "查看分类",
		Args:    cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			raw, err := fetchMetadata(app, cmd.Context(), "metadata.categories")
			if err != nil {
				return err
			}
			return printMetadataItems(app, items(raw["categories"]), []string{"ID", "名称", "图标", "颜色"}, func(item map[string]any) []string {
				return []string{text(item["id"]), text(item["name"]), text(item["icon"]), text(item["color"])}
			})
		},
	}
}

func newMetadataTagsCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "tags",
		Short: "查看清单内标签",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			raw, err := fetchMetadata(app, cmd.Context(), "metadata.tags")
			if err != nil {
				return err
			}
			var tags []map[string]any
			for _, project := range items(raw["projects"]) {
				for _, tag := range items(project["tags"]) {
					tag["projectId"] = project["id"]
					tags = append(tags, tag)
				}
			}
			sort.Slice(tags, func(i, j int) bool {
				return text(tags[i]["name"]) < text(tags[j]["name"])
			})
			return printMetadataItems(app, tags, []string{"ID", "清单", "名称", "颜色"}, func(item map[string]any) []string {
				return []string{text(item["id"]), text(item["projectId"]), text(item["name"]), text(item["color"])}
			})
		},
	}
}

func newMetadataFiltersCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "filters",
		Short: "查看命名筛选器",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			raw, err := fetchMetadata(app, cmd.Context(), "metadata.filters")
			if err != nil {
				return err
			}
			return printMetadataItems(app, items(raw["filters"]), []string{"ID", "名称", "版本"}, func(item map[string]any) []string {
				return []string{text(item["id"]), text(item["name"]), text(item["version"])}
			})
		},
	}
}

// fetchMetadata returns the raw payload because the metadata endpoint is
// open-ended: fields added by a newer server must remain visible to --json
// callers instead of being dropped by a fixed struct.
func fetchMetadata(app *App, ctx context.Context, command string) (map[string]any, error) {
	client, err := app.Client(command)
	if err != nil {
		return nil, err
	}
	var raw map[string]any
	if err := client.Get(ctx, "/v1/metadata", nil, &raw); err != nil {
		return nil, err
	}
	return raw, nil
}

func items(value any) []map[string]any {
	// Missing or malformed arrays yield an empty list so table rendering can
	// still show "no data" instead of failing the whole command.
	raw, _ := value.([]any)
	result := make([]map[string]any, 0, len(raw))
	for _, entry := range raw {
		if item, ok := entry.(map[string]any); ok {
			result = append(result, item)
		}
	}
	return result
}

func printMetadataItems(
	app *App,
	items []map[string]any,
	headers []string,
	values func(map[string]any) []string,
) error {
	if app.JSONOutput() {
		app.PrintJSON(items)
		return nil
	}
	if len(items) == 0 {
		fmt.Fprintln(app.Out, "暂无数据")
		return nil
	}
	writer := tabwriter.NewWriter(app.Out, 0, 4, 2, ' ', 0)
	fmt.Fprintln(writer, strings.Join(headers, "\t"))
	for _, item := range items {
		fmt.Fprintln(writer, strings.Join(values(item), "\t"))
	}
	return writer.Flush()
}

func text(value any) string {
	if value == nil {
		return "-"
	}
	return fmt.Sprint(value)
}

func boolText(value any) string {
	if value == true {
		return "是"
	}
	return "否"
}
